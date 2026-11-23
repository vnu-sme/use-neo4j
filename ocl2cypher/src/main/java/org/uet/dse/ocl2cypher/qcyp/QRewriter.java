package org.uet.dse.ocl2cypher.qcyp;

import java.util.ArrayList;
import java.util.List;

/** Typed, bottom-up Q traversal. Unchanged nodes and child lists retain identity. */
public class QRewriter {
    public QNode.QExpr expression(QNode.QExpr e) {
        if (e instanceof QNode.QExpr.Let x) {
            QNode.QExpr value = expression(x.value);
            QNode.QExpr body = expression(x.body);
            return value == x.value && body == x.body ? e
                    : new QNode.QExpr.Let(x.span, x.binder, value, body);
        }
        if (e instanceof QNode.QExpr.IfExpr x) {
            QNode.QExpr condition = expression(x.condition);
            QNode.QExpr thenExpr = expression(x.thenExpr);
            QNode.QExpr elseExpr = expression(x.elseExpr);
            return condition == x.condition && thenExpr == x.thenExpr && elseExpr == x.elseExpr
                    ? e : new QNode.QExpr.IfExpr(x.span, condition, thenExpr, elseExpr, x.type);
        }
        if (e instanceof QNode.QExpr.ReadAttribute x) {
            QNode.QExpr source = expression(x.source);
            return source == x.source ? e : new QNode.QExpr.ReadAttribute(x.span, source,
                    x.ownerClassKey, x.attributeName, x.type);
        }
        if (e instanceof QNode.QExpr.NavigateOne x) {
            QNode.QExpr source = expression(x.source);
            List<QNode.QExpr> qualifiers = expressions(x.qualifiers);
            return source == x.source && qualifiers == x.qualifiers ? e
                    : new QNode.QExpr.NavigateOne(x.span, source, x.associationKey,
                            x.roleName, qualifiers, x.type, x.reverse,
                            x.associationClass, x.viaAssociationClass);
        }
        if (e instanceof QNode.QExpr.TypeTest x) {
            QNode.QExpr source = expression(x.source);
            return source == x.source ? e
                    : new QNode.QExpr.TypeTest(x.span, x.testKind, source, x.targetClassKey);
        }
        if (e instanceof QNode.QExpr.TypeCast x) {
            QNode.QExpr source = expression(x.source);
            return source == x.source ? e
                    : new QNode.QExpr.TypeCast(x.span, source, x.targetClassKey);
        }
        if (e instanceof QNode.QExpr.Unary x) {
            QNode.QExpr operand = expression(x.operand);
            return operand == x.operand ? e
                    : new QNode.QExpr.Unary(x.span, x.operator, operand, x.type);
        }
        if (e instanceof QNode.QExpr.Binary x) {
            QNode.QExpr left = expression(x.left);
            QNode.QExpr right = expression(x.right);
            return left == x.left && right == x.right ? e
                    : new QNode.QExpr.Binary(x.span, x.operator, left, right, x.type);
        }
        if (e instanceof QNode.QExpr.Coerce x) {
            QNode.QExpr source = expression(x.source);
            return source == x.source ? e
                    : new QNode.QExpr.Coerce(x.span, x.kind, x.sourceType, source, x.type);
        }
        if (e instanceof QNode.QExpr.Exists3 x) {
            QNode.QPlan source = plan(x.source);
            QNode.QExpr predicate = expression(x.predicate);
            return source == x.source && predicate == x.predicate ? e
                    : new QNode.QExpr.Exists3(x.span, source, x.iterator, predicate);
        }
        if (e instanceof QNode.QExpr.ForAll3 x) {
            QNode.QPlan source = plan(x.source);
            QNode.QExpr predicate = expression(x.predicate);
            return source == x.source && predicate == x.predicate ? e
                    : new QNode.QExpr.ForAll3(x.span, source, x.iterator, predicate);
        }
        if (e instanceof QNode.QExpr.CollectionLiteral x) {
            List<QNode.QExpr> elements = expressions(x.elements);
            return elements == x.elements ? e
                    : new QNode.QExpr.CollectionLiteral(x.span, x.collectionKind,
                            elements, x.type);
        }
        if (e instanceof QNode.QExpr.IncludesFamily x) {
            QNode.QExpr source = expression(x.source);
            QNode.QExpr element = expression(x.element);
            return source == x.source && element == x.element ? e
                    : new QNode.QExpr.IncludesFamily(x.span, x.includesKind,
                            source, element, x.type);
        }
        if (e instanceof QNode.QExpr.CountFamily x) {
            QNode.QExpr source = expression(x.source);
            QNode.QExpr element = x.element == null ? null : expression(x.element);
            return source == x.source && element == x.element ? e
                    : new QNode.QExpr.CountFamily(x.span, x.countKind,
                            source, element, x.type);
        }
        if (e instanceof QNode.QExpr.SetAlgebra x) {
            QNode.QExpr left = expression(x.left);
            QNode.QExpr right = expression(x.right);
            return left == x.left && right == x.right ? e
                    : new QNode.QExpr.SetAlgebra(x.span, x.operator, left, right, x.type);
        }
        if (e instanceof QNode.QExpr.Materialize x) {
            QNode.QPlan p = plan(x.plan);
            return p == x.plan ? e : new QNode.QExpr.Materialize(x.span, p);
        }
        if (e instanceof QNode.QExpr.Variable || e instanceof QNode.QExpr.Parameter
                || e instanceof QNode.QExpr.Bottom || e instanceof QNode.QExpr.Constant) return e;
        throw new IllegalArgumentException("uncovered Q expression: " + e.getClass().getName());
    }

    public QNode.QPlan plan(QNode.QPlan p) {
        if (p instanceof QNode.QPlan.FromCollection x) {
            QNode.QExpr collection = expression(x.collection);
            return collection == x.collection ? p
                    : new QNode.QPlan.FromCollection(x.span, collection);
        }
        if (p instanceof QNode.QPlan.NavigateMany x) {
            QNode.QExpr source = expression(x.source);
            List<QNode.QExpr> qualifiers = expressions(x.qualifiers);
            return source == x.source && qualifiers == x.qualifiers ? p
                    : new QNode.QPlan.NavigateMany(x.span, source, x.associationKey,
                            x.roleName, qualifiers, x.type, x.reverse,
                            x.associationClass, x.viaAssociationClass);
        }
        if (p instanceof QNode.QPlan.Filter x) {
            QNode.QPlan source = plan(x.source);
            QNode.QExpr predicate = expression(x.predicate);
            return source == x.source && predicate == x.predicate ? p
                    : new QNode.QPlan.Filter(x.span, source, x.iterator,
                            predicate, x.isSelect);
        }
        if (p instanceof QNode.QPlan.Collect x) {
            QNode.QPlan source = plan(x.source);
            QNode.QExpr body = expression(x.body);
            return source == x.source && body == x.body ? p
                    : new QNode.QPlan.Collect(x.span, source, x.iterator, body);
        }
        if (p instanceof QNode.QPlan.Distinct x) {
            QNode.QPlan source = plan(x.source);
            return source == x.source ? p : new QNode.QPlan.Distinct(x.span, source);
        }
        if (p instanceof QNode.QPlan.PlanLet x) {
            QNode.QExpr value = expression(x.value);
            QNode.QPlan body = plan(x.body);
            return value == x.value && body == x.body ? p
                    : new QNode.QPlan.PlanLet(x.span, x.binder, value, body);
        }
        if (p instanceof QNode.QPlan.ScanClass) return p;
        throw new IllegalArgumentException("uncovered Q plan: " + p.getClass().getName());
    }

    private List<QNode.QExpr> expressions(List<QNode.QExpr> input) {
        List<QNode.QExpr> output = null;
        for (int i = 0; i < input.size(); i++) {
            QNode.QExpr old = input.get(i);
            QNode.QExpr next = expression(old);
            if (next != old && output == null) output = new ArrayList<>(input);
            if (output != null) output.set(i, next);
        }
        return output == null ? input : List.copyOf(output);
    }
}
