package org.uet.dse.ocl2cypher.qcyp;

import java.util.ArrayList;
import java.util.List;
import org.uet.dse.ocl2cypher.core.CoreDeclaration;
import org.uet.dse.ocl2cypher.core.CoreExpr;
import org.uet.dse.ocl2cypher.core.CoreInvariant;
import org.uet.dse.ocl2cypher.diagnostics.Result;
import org.uet.dse.ocl2cypher.diagnostics.Stage;
import org.uet.dse.ocl2cypher.runtime.OclType;

/**
 * {@code T_G}: typed Core OCL_IR to Q_CYP.
 *
 * <p>Invariant bodies are translated independently of concrete snapshot contents.
 * Fresh auxiliary binders are allocated for scans.
 */
public final class QCypTranslator {

    private QCypTranslator() {
    }

    /** Translate one invariant to its violation-ID query. */
    public static Result<QQuery> translate(CoreInvariant invariant) {
        try {
            QNode.QExpr body = NormQ.normalizeExpr(transE(invariant.body()));
            QQuery query = QOptimizer.optimize(new QQuery(body,
                    invariant.contextClassKey(), invariant.selfVariable()));
            List<QValidator.Error> errors = QValidator.validate(query);
            if (!errors.isEmpty()) {
                throw new IllegalStateException("T_QCYP_WELL_FORMEDNESS: " + errors);
            }
            return Result.success(query);
        } catch (IllegalArgumentException | IllegalStateException e) {
            return Result.failure(Stage.T_G, "T_G_SYNTAX", e.getMessage());
        }
    }

    static QNode.QExpr transE(CoreExpr e) {
        if (e instanceof CoreExpr.LiteralBoolean lb) {
            return new QNode.QExpr.Constant(lb.span, OclType.BOOLEAN, lb.literal);
        }
        if (e instanceof CoreExpr.LiteralInteger li) {
            return new QNode.QExpr.Constant(li.span, OclType.INTEGER, li.literal);
        }
        if (e instanceof CoreExpr.LiteralReal lr) {
            return new QNode.QExpr.Constant(lr.span, OclType.REAL, lr.literal);
        }
        if (e instanceof CoreExpr.LiteralString ls) {
            return new QNode.QExpr.Constant(ls.span, OclType.STRING, ls.literal);
        }
        if (e instanceof CoreExpr.Bottom b) {
            return new QNode.QExpr.Bottom(b.span, b.type());
        }
        if (e instanceof CoreExpr.Variable v) {
            return new QNode.QExpr.Variable(v.span, v.declaration);
        }
        if (e instanceof CoreExpr.AttributeRead ar) {
            QNode.QExpr src = transE(ar.source);
            return new QNode.QExpr.ReadAttribute(ar.span, src, ar.ownerClassKey,
                    ar.attributeName, ar.type());
        }
        if (e instanceof CoreExpr.Navigation nav) {
            if (nav.kind == CoreExpr.NavKind.TO_ONE) {
                QNode.QExpr src = transE(nav.source);
                List<QNode.QExpr> quals = quals(nav.qualifiers);
                return new QNode.QExpr.NavigateOne(nav.span, src, nav.associationKey,
                        nav.roleName, quals, nav.type(), nav.reverse, false,
                        nav.viaAssociationClass);
            }
            return new QNode.QExpr.Materialize(nav.span, planForNavigation(nav));
        }
        if (e instanceof CoreExpr.AssociationClassNavigation acn) {
            if (acn.kind == CoreExpr.NavKind.TO_ONE) {
                QNode.QExpr src = transE(acn.source);
                return new QNode.QExpr.NavigateOne(acn.span, src, acn.associationClassKey,
                        acn.navigationSource, quals(acn.qualifiers), acn.type(),
                        acn.receiverIsTarget, true);
            }
            return new QNode.QExpr.Materialize(acn.span, planForAcNavigation(acn));
        }
        if (e instanceof CoreExpr.Let let) {
            QNode.QExpr v = transE(let.value);
            QNode.QExpr body = transE(let.inExpr);
            return new QNode.QExpr.Let(let.span, let.binder, v, body);
        }
        if (e instanceof CoreExpr.IfExpr iff) {
            QNode.QExpr c = transE(iff.condition);
            QNode.QExpr t = transE(iff.thenExpr);
            QNode.QExpr el = transE(iff.elseExpr);
            return new QNode.QExpr.IfExpr(iff.span, c, t, el, iff.type());
        }
        if (e instanceof CoreExpr.Coerce cc) {
            QNode.QExpr src = transE(cc.source);
            return new QNode.QExpr.Coerce(cc.span, cc.kind, cc.sourceType, src, cc.type());
        }
        if (e instanceof CoreExpr.AllInstances ai) {
            QNode.QPlan scan = new QNode.QPlan.ScanClass(ai.span, ai.classKey,
                    new CoreDeclaration(0, ai.classKey, CoreDeclaration.Kind.ITERATOR,
                            OclType.clazz(ai.classKey)));
            return new QNode.QExpr.Materialize(ai.span, scan);
        }
        if (e instanceof CoreExpr.TypeTest tt) {
            QNode.QExpr src = transE(tt.source);
            return new QNode.QExpr.TypeTest(tt.span, tt.kind, src, tt.targetClassKey);
        }
        if (e instanceof CoreExpr.TypeCast tc) {
            QNode.QExpr src = transE(tc.source);
            return new QNode.QExpr.TypeCast(tc.span, src, tc.targetClassKey);
        }
        if (e instanceof CoreExpr.Unary u) {
            return new QNode.QExpr.Unary(u.span, u.operator, transE(u.operand), u.type());
        }
        if (e instanceof CoreExpr.Binary b) {
            return new QNode.QExpr.Binary(b.span, b.operator, transE(b.left), transE(b.right),
                    b.type());
        }
        if (e instanceof CoreExpr.CollectionLiteral cl) {
            List<QNode.QExpr> els = new ArrayList<>();
            for (CoreExpr el : cl.elements) {
                els.add(transE(el));
            }
            return new QNode.QExpr.CollectionLiteral(cl.span, cl.kind, els, cl.type());
        }
        if (e instanceof CoreExpr.Iterator it) {
            return transIteratorAsExpr(it);
        }
        throw new IllegalStateException("no T_E case for " + e.getClass().getSimpleName());
    }

    private static QNode.QExpr transIteratorAsExpr(CoreExpr.Iterator it) {
        return switch (it.iteratorKind) {
            case EXISTS -> {
                QNode.QPlan src = asPlanTranslate(it.source);
                QNode.QExpr pred = transE(it.body);
                yield new QNode.QExpr.Exists3(it.span, src, it.iterator, pred);
            }
            case FORALL -> {
                QNode.QPlan src = asPlanTranslate(it.source);
                QNode.QExpr pred = transE(it.body);
                yield new QNode.QExpr.ForAll3(it.span, src, it.iterator, pred);
            }
            case IS_UNIQUE -> translateIsUnique(it);
            case SELECT, REJECT, COLLECT -> new QNode.QExpr.Materialize(it.span,
                    translateIteratorAsPlan(it));
        };
    }

    /**
     * Normalize {@code isUnique(x | body)} into existing canonical Q
     * constructors: collect the atomic images, deduplicate them with total
     * typed equality, then compare the two certified cardinalities.
     */
    private static QNode.QExpr translateIsUnique(CoreExpr.Iterator it) {
        QNode.QPlan collected = new QNode.QPlan.Collect(it.span,
                asPlanTranslate(it.source), it.iterator, transE(it.body));
        QNode.QExpr allImages = new QNode.QExpr.Materialize(it.span, collected);
        QNode.QExpr distinctImages = new QNode.QExpr.Materialize(it.span,
                new QNode.QPlan.Distinct(it.span, collected));
        QNode.QExpr allSize = new QNode.QExpr.Unary(it.span,
                CoreExpr.UnaryOp.COLLECTION_SIZE, allImages, OclType.INTEGER);
        QNode.QExpr distinctSize = new QNode.QExpr.Unary(it.span,
                CoreExpr.UnaryOp.COLLECTION_SIZE, distinctImages, OclType.INTEGER);
        return new QNode.QExpr.Binary(it.span, CoreExpr.BinaryOp.VALUE_EQUAL,
                allSize, distinctSize, OclType.BOOLEAN);
    }

    static QNode.QPlan transP(CoreExpr e) {
        if (e instanceof CoreExpr.Navigation nav) {
            return planForNavigation(nav);
        }
        if (e instanceof CoreExpr.AssociationClassNavigation acn) {
            return planForAcNavigation(acn);
        }
        if (e instanceof CoreExpr.AllInstances ai) {
            return new QNode.QPlan.ScanClass(ai.span, ai.classKey,
                    new CoreDeclaration(0, ai.classKey, CoreDeclaration.Kind.ITERATOR,
                            OclType.clazz(ai.classKey)));
        }
        if (e instanceof CoreExpr.Iterator it) {
            return translateIteratorAsPlan(it);
        }
        return new QNode.QPlan.FromCollection(e.span, transE(e));
    }

    static QNode.QPlan translateIteratorAsPlan(CoreExpr.Iterator it) {
        QNode.QPlan src = asPlanTranslate(it.source);
        return switch (it.iteratorKind) {
            case SELECT -> new QNode.QPlan.Filter(it.span, src, it.iterator, transE(it.body), true);
            case REJECT -> new QNode.QPlan.Filter(it.span, src, it.iterator, transE(it.body), false);
            case COLLECT -> new QNode.QPlan.Collect(it.span, src, it.iterator, transE(it.body));
            case EXISTS, FORALL, IS_UNIQUE -> throw new IllegalStateException(
                    "exists/forAll/isUnique translate as QExpr, not as a plan");
        };
    }

    private static QNode.QPlan asPlanTranslate(CoreExpr source) {
        if (source instanceof CoreExpr.Navigation
                || source instanceof CoreExpr.AssociationClassNavigation
                || source instanceof CoreExpr.AllInstances
                || source instanceof CoreExpr.Iterator) {
            return transP(source);
        }
        return new QNode.QPlan.FromCollection(source.span, transE(source));
    }

    private static QNode.QPlan planForNavigation(CoreExpr.Navigation nav) {
        QNode.QExpr src = transE(nav.source);
        List<QNode.QExpr> quals = quals(nav.qualifiers);
        return new QNode.QPlan.NavigateMany(nav.span, src, nav.associationKey,
                nav.roleName, quals, nav.type(), nav.reverse, false,
                nav.viaAssociationClass);
    }

    private static QNode.QPlan planForAcNavigation(CoreExpr.AssociationClassNavigation acn) {
        QNode.QExpr src = transE(acn.source);
        List<QNode.QExpr> quals = quals(acn.qualifiers);
        return new QNode.QPlan.NavigateMany(acn.span, src, acn.associationClassKey,
                acn.navigationSource, quals, acn.type(), acn.receiverIsTarget, true);
    }

    private static List<QNode.QExpr> quals(List<CoreExpr> xs) {
        List<QNode.QExpr> r = new ArrayList<>();
        for (CoreExpr x : xs) {
            r.add(transE(x));
        }
        return List.copyOf(r);
    }
}
