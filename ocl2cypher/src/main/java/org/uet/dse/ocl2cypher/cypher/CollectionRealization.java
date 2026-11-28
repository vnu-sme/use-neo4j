package org.uet.dse.ocl2cypher.cypher;

import static org.uet.dse.ocl2cypher.cypher.CypherArtifacts.*;

import java.util.List;
import java.util.Optional;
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
        return new CaseExpr(List.of(
                new WhenThen(isBottom(src), CypherArtifacts.bottomLiteral(OclType.BOOLEAN))),
                CypherArtifacts.taggedScalar(OclType.BOOLEAN, value));
    }

    /**
     * Plan→Expr bridge. For the Slice-B case the plan is a filtered/collected
     * navigation; the materialized value is the tagged collection of the
     * plan's element tags. When the plan source is bottom the whole-collection
     * bottom is kept, not an empty collection.
     */
    CypherExpr realizeMaterialize(QNode.QExpr.Materialize mat, Ctx ctx) {
        MaterializedPlan mp = materializePlan(mat.plan, ctx);
        // Items are already tagged element maps.
        return owner.bindOnce("materializedPlan", mp.value(), plan -> {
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
                        new WhenThen(anyBottom, CypherArtifacts.bottomLiteral(OclType.BOOLEAN))),
                        CypherArtifacts.taggedScalar(OclType.BOOLEAN, new BooleanLiteral(!exists)));
            });
        });
    }

    private MaterializedPlan planValue(CypherExpr items, CypherExpr bottomGuard) {
        return new MaterializedPlan(new MapExpr(List.of(
                new MapEntry(CypherArtifacts.OCL_ITEMS, items),
                new MapEntry(CypherArtifacts.OCL_BOTTOM, bottomGuard))));
    }

    private MaterializedPlan bindPlanOnce(String base, MaterializedPlan plan,
            java.util.function.BiFunction<CypherExpr, CypherExpr, MaterializedPlan> body) {
        String alias = owner.fresh(base);
        CypherExpr reference = new VariableExpr(alias);
        CypherExpr items = new PropertyAccess(reference, CypherArtifacts.OCL_ITEMS);
        CypherExpr bottom = new PropertyAccess(reference, CypherArtifacts.OCL_BOTTOM);
        MaterializedPlan transformed = body.apply(items, bottom);
        return new MaterializedPlan(owner.bindOnce(alias, plan.value(), transformed.value()));
    }

    MaterializedPlan materializePlan(QNode.QPlan plan, Ctx ctx) {
        if (plan instanceof QNode.QPlan.FromCollection fc) {
            CypherExpr source = owner.realizeExpr(fc.collection, ctx);
            return new MaterializedPlan(owner.bindOnce("collectionSource", source, value ->
                    planValue(new PropertyAccess(value, CypherArtifacts.OCL_ITEMS),
                            isBottom(value)).value()));
        }
        if (plan instanceof QNode.QPlan.NavigateMany nav) {
            if (nav.associationClass) {
                return materializeAssociationClassPlan(nav, ctx);
            }
            if (nav.viaAssociationClass) {
                return materializeParticipantThroughAssociationClassPlan(nav, ctx);
            }
            CypherExpr src = owner.realizeExpr(nav.source, ctx);
            Optional<String> boundSourceAlias = ctx.nodeAlias(nav.source);
            String roleParam = owner.fresh("__oclRole");
            owner.addParam(roleParam, "Physical:Role", QueryParameter.Origin.GENERATED, nav.roleName);
            CypherExpr value = owner.bindOnce("navigationSource", src, source ->
                    owner.navigation.bindQualifiersOnce(nav.qualifiers, ctx, qualifierValues -> {
            String o = owner.fresh("o");
            String t = owner.fresh("t");
            NodePattern sourceNode = boundSourceAlias
                    .map(alias -> new NodePattern(alias, List.of(), List.of()))
                    .orElseGet(() -> new NodePattern(o, List.of("Object"),
                            owner.withModel(new PropertyMapEntry("use_id", payload(source)))));
            Pattern navP = new Pattern(List.of(new PathPattern(
                    List.of(sourceNode,
                            new NodePattern(t, List.of("Object"), owner.modelProperty())),
                    List.of(new RelPattern(owner.fresh("rel"), owner.navigation.binaryLinkType(nav.associationKey),
                             nav.reverse ? RelDirection.INCOMING : RelDirection.OUTGOING,
                             owner.navigation.navigationProperties(roleParam, nav.associationKey, nav.reverse,
                                    qualifierValues))))));
            CypherQuery sub = new CypherQuery(List.of(
                    new MatchClause(navP, null),
                    new ReturnClause(nav.type.kind() == OclType.Kind.SET,
                            List.of(new ProjectionItem(taggedObject(t, nav.type.elementType()),
                                    null)))),
                    true);
            return planValue(new CollectSubquery(sub),
                    or(isBottom(source), owner.navigation.qualifierBottom(qualifierValues))).value();
            }));
            return new MaterializedPlan(value);
        }
        if (plan instanceof QNode.QPlan.Filter flt) {
            MaterializedPlan inner = materializePlan(flt.source, ctx);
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
                return new MaterializedPlan(owner.bindOnce("filterRows", evaluated, rows -> {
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
                    return planValue(filteredItems, innerBottom).value();
                }));
            });
        }
        if (plan instanceof QNode.QPlan.Collect collect) {
            MaterializedPlan inner = materializePlan(collect.source, ctx);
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
            MaterializedPlan inner = materializePlan(distinct.source, ctx);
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
            MaterializedPlan body = materializePlan(let.body, bodyCtx);
            return new MaterializedPlan(owner.bindOnce(alias, value, body.value()));
        }
        throw new RealizeError("R_UNCOVERED_CONSTRUCTOR",
                "materialize of plan " + plan.getClass().getSimpleName() + " is future work");
    }

    private MaterializedPlan materializeAssociationClassPlan(QNode.QPlan.NavigateMany nav,
                                                              Ctx ctx) {
        CypherExpr src = owner.realizeExpr(nav.source, ctx);
        String roleParam = owner.fresh("__oclRole");
        owner.addParam(roleParam, "Physical:Role", QueryParameter.Origin.GENERATED, nav.roleName);
        CypherExpr value = owner.bindOnce("associationSource", src, source ->
                owner.navigation.bindQualifiersOnce(nav.qualifiers, ctx, qualifierValues -> {
        String participant = owner.fresh("participant");
        String occurrence = owner.fresh("associationClass");
        Pattern pattern = owner.navigation.associationClassObjectPath(
                participant, occurrence, source, roleParam, nav.associationKey,
                nav.reverse, qualifierValues);
        CypherQuery sub = new CypherQuery(List.of(
                new MatchClause(pattern, null),
                new ReturnClause(nav.type.kind() == OclType.Kind.SET,
                        List.of(new ProjectionItem(
                                taggedObject(occurrence, nav.type.elementType()), null)))),
                true);
        return planValue(new CollectSubquery(sub),
                or(isBottom(source), owner.navigation.qualifierBottom(qualifierValues))).value();
        }));
        return new MaterializedPlan(value);
    }

    private MaterializedPlan materializeParticipantThroughAssociationClassPlan(
            QNode.QPlan.NavigateMany nav, Ctx ctx) {
        CypherExpr src = owner.realizeExpr(nav.source, ctx);
        String roleParam = owner.fresh("__oclRole");
        owner.addParam(roleParam, "Physical:Role", QueryParameter.Origin.GENERATED, nav.roleName);
        CypherExpr value = owner.bindOnce("associationSource", src, sourceValue ->
                owner.navigation.bindQualifiersOnce(nav.qualifiers, ctx, qualifierValues -> {
        String source = owner.fresh("participant");
        String occurrence = owner.fresh("associationClass");
        String target = owner.fresh("target");
        Pattern pattern = owner.navigation.associationClassParticipantPath(source, occurrence, target,
                sourceValue, roleParam, nav.associationKey, nav.reverse, qualifierValues);
        CypherQuery sub = new CypherQuery(List.of(
                new MatchClause(pattern, null),
                new ReturnClause(nav.type.kind() == OclType.Kind.SET,
                        List.of(new ProjectionItem(taggedObject(target, nav.type.elementType()), null)))),
                true);
        return planValue(new CollectSubquery(sub),
                or(isBottom(sourceValue), owner.navigation.qualifierBottom(qualifierValues))).value();
        }));
        return new MaterializedPlan(value);
    }

    private CypherExpr foldPlanPredicates(QNode.QPlan plan,
                                                CoreDeclaration binder,
                                                QNode.QExpr predicate, Ctx ctx) {
        MaterializedPlan mp = materializePlan(plan, ctx);
        String x = owner.fresh("x");
        Ctx sub = ctx.child();
        sub.bind(binder, new VariableExpr(x));
        CypherExpr pred = owner.realizeExpr(predicate, sub);
        return owner.bindOnce("foldInputPlan", mp.value(), planValue ->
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
