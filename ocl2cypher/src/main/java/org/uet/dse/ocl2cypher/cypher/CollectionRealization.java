package org.uet.dse.ocl2cypher.cypher;

import static org.uet.dse.ocl2cypher.cypher.CypherArtifacts.*;

import java.util.List;
import org.uet.dse.ocl2cypher.core.CoreDeclaration;
import org.uet.dse.ocl2cypher.cypher.CypherAst.*;
import org.uet.dse.ocl2cypher.graph.GraphModel;
import org.uet.dse.ocl2cypher.qcyp.QNode;
import org.uet.dse.ocl2cypher.runtime.OclType;
import org.uet.dse.ocl2cypher.cypher.Realization.*;

/** Collections rules using the shared compilation context. */
final class CollectionRealization {
    private final Realization owner;

    CollectionRealization(Realization owner) {
        this.owner = owner;
    }

    CypherExpr realizeMembership(CypherExpr src, CypherExpr el, boolean exclude) {
        CypherExpr items = new PropertyAccess(src, CypherArtifacts.OCL_ITEMS);
        String x = owner.fresh("x");
        CypherExpr memberEq = owner.scalars.atomicTaggedEqual(new VariableExpr(x), el);
        CypherExpr anyMember = new QuantifiedPredicateExpression(
                QuantifierKind.ANY, x, items, memberEq);
        CypherExpr value = exclude ? new UnaryExpr(UnaryOp.NOT, anyMember) : anyMember;
        // USE (StandardOperationsCollection): includes/excludes on an undefined
        // collection are false, not undefined.
        return defaultedWhenBottom(isBottom(src), OclType.BOOLEAN, new BooleanLiteral(false), value);
    }

    /**
     * Plan→Expr bridge. For the Slice-B case the plan is a filtered/collected
     * navigation; the materialized value is the tagged collection of the
     * plan's element tags. When the plan source is bottom the whole-collection
     * bottom is kept, not an empty collection.
     */
    CypherExpr realizeMaterialize(QNode.QExpr.Materialize mat, Ctx ctx) {
        CypherExpr materialized = materializePlan(mat.plan, ctx);
        // Items are already tagged element maps.
        return owner.bindOnce("materializedPlan", materialized, plan -> {
            CypherExpr bottom = new PropertyAccess(plan, CypherArtifacts.OCL_BOTTOM);
            CypherExpr items = new PropertyAccess(plan, CypherArtifacts.OCL_ITEMS);
            return new CaseExpr(List.of(
                    new WhenThen(bottom, CypherArtifacts.bottomLiteral(mat.type))),
                    CypherArtifacts.collectionTag(mat.type, items));
        });
    }

    CypherExpr realizeQuantifier(QNode.QPlan source, CoreDeclaration iterator,
            QNode.QExpr predicate, Ctx ctx, boolean exists) {
        CypherExpr folded = foldPlanPredicates(source, iterator, predicate, ctx);
        return owner.bindOnce(exists ? "existsFold" : "forAllFold", folded, fold -> {
            CypherExpr bottom = new PropertyAccess(fold, CypherArtifacts.OCL_BOTTOM);
            CypherExpr predicates = new PropertyAccess(fold, "predicates");
            return owner.bindOnce(exists ? "existsPredicates" : "forAllPredicates", predicates, preds -> {
                CypherExpr decisive = anyPredValue(preds, exists);
                CypherExpr anyBottom = anyPredBottom(preds);
                return new CaseExpr(List.of(
                        new WhenThen(bottom, CypherArtifacts.bottomLiteral(OclType.BOOLEAN)),
                        new WhenThen(decisive, CypherArtifacts.taggedScalar(OclType.BOOLEAN,
                                new BooleanLiteral(exists))),
                        // USE (ExpQuery.evalExistsOrForAll0) reads an undefined
                        // predicate as false: for forAll that is decisive, for
                        // exists the result is false as well.
                        new WhenThen(anyBottom, CypherArtifacts.taggedScalar(OclType.BOOLEAN,
                                new BooleanLiteral(false)))),
                        CypherArtifacts.taggedScalar(OclType.BOOLEAN, new BooleanLiteral(!exists)));
            });
        });
    }

    /** A materialized plan is one carrier, so its items and bottom flag share evaluation. */
    private CypherExpr planValue(CypherExpr items, CypherExpr bottomGuard) {
        return new MapExpr(List.of(
                new MapEntry(CypherArtifacts.OCL_ITEMS, items),
                new MapEntry(CypherArtifacts.OCL_BOTTOM, bottomGuard)));
    }

    private CypherExpr bindPlanOnce(String base, CypherExpr plan,
            java.util.function.BiFunction<CypherExpr, CypherExpr, CypherExpr> body) {
        String alias = owner.fresh(base);
        CypherExpr reference = new VariableExpr(alias);
        CypherExpr items = new PropertyAccess(reference, CypherArtifacts.OCL_ITEMS);
        CypherExpr bottom = new PropertyAccess(reference, CypherArtifacts.OCL_BOTTOM);
        CypherExpr transformed = body.apply(items, bottom);
        return owner.bindOnce(alias, plan, transformed);
    }

    CypherExpr materializePlan(QNode.QPlan plan, Ctx ctx) {
        if (plan instanceof QNode.QPlan.FromCollection fc) {
            CypherExpr source = owner.realizeExpr(fc.collection, ctx);
            return owner.bindOnce("collectionSource", source, value ->
                    planValue(new PropertyAccess(value, CypherArtifacts.OCL_ITEMS),
                            isBottom(value)));
        }
        if (plan instanceof QNode.QPlan.NavigateMany nav) {
            return collectNavigation(nav, ctx, owner.navigation.patternFor(nav.associationClass,
                    nav.viaAssociationClass, ctx.nodeAlias(nav.source), nav.associationKey,
                    nav.reverse));
        }
        if (plan instanceof QNode.QPlan.Filter flt) {
            CypherExpr inner = materializePlan(flt.source, ctx);
            String x = owner.fresh("x");
            Ctx filtered = ctx.child();
            filtered.bind(flt.iterator, new VariableExpr(x));
            // pred is a tagged Boolean₃ map expressed over the element alias x,
            // It is bound inside the comprehension and evaluated once per item.
            CypherExpr pred = owner.realizeExpr(flt.predicate, filtered);
            // USE defaults an undefined filter predicate to false per
            // occurrence: select drops it and reject keeps it. Only a bottom
            // source collection makes the resulting plan whole-bottom.
            return bindPlanOnce("filterInputPlan", inner, (innerItems, innerBottom) -> {
                CypherExpr evaluatedEntry = owner.bindOnce("filterPredicate", pred, predicate ->
                        new MapExpr(List.of(
                                new MapEntry("item", new VariableExpr(x)),
                                new MapEntry("predicate", predicate))));
                CypherExpr evaluated = new ListComprehension(x, innerItems, null,
                        evaluatedEntry);
                return owner.bindOnce("filterRows", evaluated, rows -> {
                    String rowName = owner.fresh("filterRow");
                    CypherExpr row = new VariableExpr(rowName);
                    CypherExpr predicate = new PropertyAccess(row, "predicate");
                    CypherExpr predicateTrue = isDefinedBoolean(predicate, true);
                    CypherExpr keep = flt.isSelect
                            ? predicateTrue
                            : new BinaryExpr(BinaryOp.OR,
                                    new BinaryExpr(BinaryOp.EQUAL,
                                            new PropertyAccess(predicate,
                                                    CypherArtifacts.OCL_BOTTOM),
                                            new BooleanLiteral(true)),
                                    new BinaryExpr(BinaryOp.EQUAL,
                                            new PropertyAccess(predicate,
                                                    CypherArtifacts.OCL_VALUE),
                                            new BooleanLiteral(false)));
                    CypherExpr filteredItems = new ListComprehension(rowName, rows,
                            keep, new PropertyAccess(row, "item"));
                    return planValue(filteredItems, innerBottom);
                });
            });
        }
        if (plan instanceof QNode.QPlan.Collect collect) {
            CypherExpr inner = materializePlan(collect.source, ctx);
            String x = owner.fresh("x");
            Ctx collected = ctx.child();
            collected.bind(collect.iterator, new VariableExpr(x));
            // collect always yields a Bag.  A bottom predicate result is kept
            // as an element of that Bag; only a bottom source makes the whole
            // collection bottom.
            CypherExpr body = owner.realizeExpr(collect.body, collected);
            return bindPlanOnce("collectInputPlan", inner, (innerItems, innerBottom) ->
                    planValue(new ListComprehension(x, innerItems, null, body),
                            innerBottom));
        }
        if (plan instanceof QNode.QPlan.ScanClass scan) {
            String ck = owner.fresh("__oclClass");
            owner.addParam(ck, "Physical:ClassKey", QueryParameter.Origin.GENERATED,
                    scan.classKey);
            String o = owner.fresh("o");
            String direct = owner.fresh("directClass");
            String c = owner.fresh("c");
            Pattern scanP = new Pattern(List.of(new PathPattern(
                    List.of(new NodePattern(o, List.of("Object"), owner.modelProperty()),
                            new NodePattern(direct, List.of("UmlClass"), owner.modelProperty()),
                            new NodePattern(c, List.of("UmlClass"),
                                    List.of(new PropertyMapEntry("modelKey", owner.modelKeyExpr()),
                                            new PropertyMapEntry("classKey",
                                            new ParameterExpr(ck))))),
                    List.of(new RelPattern(null, GraphModel.INSTANCE_OF,
                            RelDirection.OUTGOING, List.of()),
                            new RelPattern(null, GraphModel.EXTENDS, RelDirection.OUTGOING,
                                    List.of(), 0, owner.navigation.inheritanceBound())))));
            CypherQuery sub = new CypherQuery(List.of(
                    new MatchClause(scanP, null),
                    new ReturnClause(true, List.of(new ProjectionItem(
                            taggedObject(o, OclType.clazz(scan.classKey)), null)))),
                    true);
            return planValue(new CollectSubquery(sub), new BooleanLiteral(false));
        }
        if (plan instanceof QNode.QPlan.Distinct distinct) {
            CypherExpr inner = materializePlan(distinct.source, ctx);
            return bindPlanOnce("distinctInputPlan", inner, (innerItems, innerBottom) ->
                    planValue(owner.scalars.distinctAtomicItems(innerItems), innerBottom));
        }
        if (plan instanceof QNode.QPlan.PlanLet let) {
            int uses = QNode.referenceCount(let.body, let.binder);
            if (uses == 0) {
                return materializePlan(let.body, ctx);
            }
            CypherExpr value = owner.realizeExpr(let.value, ctx);
            Ctx bodyCtx = ctx.child();
            if (uses == 1) {
                bodyCtx.bind(let.binder, value);
                return materializePlan(let.body, bodyCtx);
            }
            String alias = owner.fresh("planLetValue");
            bodyCtx.bind(let.binder, new VariableExpr(alias));
            return owner.bindOnce(alias, value, materializePlan(let.body, bodyCtx));
        }
        throw new RealizeError("R_UNCOVERED_CONSTRUCTOR",
                "materialize of plan " + plan.getClass().getSimpleName() + " is future work");
    }

    /**
     * Shared shape of every to-many navigation: the source and the qualifiers are
     * bound once, one MATCH subquery collects the tagged targets, and the plan is
     * bottom when the source or a qualifier is.
     */
    private CypherExpr collectNavigation(QNode.QPlan.NavigateMany nav, Ctx ctx,
                                         NavigationRealization.NavigationPattern pattern) {
        CypherExpr src = owner.realizeExpr(nav.source, ctx);
        String roleParam = owner.navigation.roleParameter(nav.roleName);
        String sourceBase = nav.associationClass || nav.viaAssociationClass
                ? "associationSource" : "navigationSource";
        return owner.bindOnce(sourceBase, src, source ->
                owner.navigation.bindQualifiersOnce(nav.qualifiers, ctx, qualifierValues -> {
                    NavigationRealization.NavigationMatch match =
                            pattern.build(source, roleParam, qualifierValues);
                    CypherQuery sub = new CypherQuery(List.of(
                            new MatchClause(match.pattern(), null),
                            new ReturnClause(nav.type.kind() == OclType.Kind.SET,
                                    List.of(new ProjectionItem(
                                            taggedObject(match.target(), nav.type.elementType()),
                                            null)))),
                            true);
                    return planValue(new CollectSubquery(sub),
                            or(isBottom(source), owner.navigation.qualifierBottom(qualifierValues)));
                }));
    }

    private CypherExpr foldPlanPredicates(QNode.QPlan plan,
                                                CoreDeclaration binder,
                                                QNode.QExpr predicate, Ctx ctx) {
        CypherExpr materialized = materializePlan(plan, ctx);
        String x = owner.fresh("x");
        Ctx sub = ctx.child();
        sub.bind(binder, new VariableExpr(x));
        CypherExpr pred = owner.realizeExpr(predicate, sub);
        return owner.bindOnce("foldInputPlan", materialized, planValue ->
                new MapExpr(List.of(
                        new MapEntry("predicates", new ListComprehension(x,
                                new PropertyAccess(planValue, CypherArtifacts.OCL_ITEMS),
                                null, pred)),
                        new MapEntry(CypherArtifacts.OCL_BOTTOM,
                                new PropertyAccess(planValue,
                                        CypherArtifacts.OCL_BOTTOM)))));
    }

    /**
     * {@code any(p IN preds WHERE p.__oclBottom = true)} — the tagged predicate
     * elements are already Boolean₃ maps, so "some predicate is bottom" is a
     * single quantified check over the list, not native null testing.
     */
    private CypherExpr anyPredBottom(CypherExpr preds) {
        String p = owner.fresh("p");
        CypherExpr cond = new BinaryExpr(BinaryOp.EQUAL,
                new PropertyAccess(new VariableExpr(p), CypherArtifacts.OCL_BOTTOM),
                new BooleanLiteral(true));
        return new QuantifiedPredicateExpression(QuantifierKind.ANY, p, preds, cond);
    }

    private CypherExpr anyPredValue(CypherExpr preds, boolean value) {
        String p = owner.fresh("p");
        return new QuantifiedPredicateExpression(QuantifierKind.ANY, p, preds,
                isDefinedBoolean(new VariableExpr(p), value));
    }
}
