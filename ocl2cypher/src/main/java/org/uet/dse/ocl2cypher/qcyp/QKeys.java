package org.uet.dse.ocl2cypher.qcyp;

import java.util.List;

/**
 * Injective structural key of a Q tree, used to recognise repeated subtrees.
 *
 * <p>Each node contributes its class, its type and its own attributes, then the
 * keys of its {@link QNode#children() children}. Every string is written with a
 * length prefix, so no literal value can imitate the key syntax: equal keys
 * imply structurally equal trees. Declarations are identified by id.
 */
public final class QKeys {
    private QKeys() {
    }

    public static String structuralKey(QNode node) {
        StringBuilder out = new StringBuilder();
        append(out, node);
        return out.toString();
    }

    private static void append(StringBuilder out, QNode node) {
        text(out, node.getClass().getSimpleName());
        text(out, String.valueOf(node instanceof QNode.QExpr e ? e.type : ((QNode.QPlan) node).type));
        for (Object attribute : attributes(node)) {
            text(out, String.valueOf(attribute));
        }
        out.append('(');
        for (QNode child : node.children()) {
            append(out, child);
        }
        out.append(')');
    }

    private static void text(StringBuilder out, String value) {
        out.append(value.length()).append(':').append(value);
    }

    /** Node attributes that are not children; the count is fixed per node class. */
    private static List<Object> attributes(QNode node) {
        return switch (node) {
            case QNode.QExpr.Variable x -> List.of(x.declaration.id());
            case QNode.QExpr.Parameter x -> List.of(x.parameter.name());
            case QNode.QExpr.Constant x ->
                    List.of(x.literalValue.getClass().getName(), x.literalValue);
            case QNode.QExpr.Coerce x -> List.of(x.kind, x.sourceType);
            case QNode.QExpr.Let x -> List.of(x.binder.id());
            case QNode.QExpr.ReadAttribute x -> List.of(x.ownerClassKey, x.attributeName);
            case QNode.QExpr.NavigateOne x -> List.of(x.associationKey, x.roleName,
                    x.reverse, x.associationClass, x.viaAssociationClass);
            case QNode.QExpr.TypeTest x -> List.of(x.testKind, x.targetClassKey);
            case QNode.QExpr.TypeCast x -> List.of(x.targetClassKey);
            case QNode.QExpr.Unary x -> List.of(x.operator);
            case QNode.QExpr.Binary x -> List.of(x.operator);
            case QNode.QExpr.Exists3 x -> List.of(x.iterator.id());
            case QNode.QExpr.ForAll3 x -> List.of(x.iterator.id());
            case QNode.QPlan.ScanClass x -> List.of(x.classKey, x.variable.id());
            case QNode.QPlan.NavigateMany x -> List.of(x.associationKey, x.roleName,
                    x.reverse, x.associationClass, x.viaAssociationClass);
            case QNode.QPlan.Filter x -> List.of(x.iterator.id(), x.isSelect);
            case QNode.QPlan.Collect x -> List.of(x.iterator.id());
            case QNode.QPlan.PlanLet x -> List.of(x.binder.id());
            case QNode.QExpr.Bottom x -> List.of();
            case QNode.QExpr.IfExpr x -> List.of();
            case QNode.QExpr.CollectionLiteral x -> List.of();
            case QNode.QExpr.Materialize x -> List.of();
            case QNode.QPlan.FromCollection x -> List.of();
            case QNode.QPlan.Distinct x -> List.of();
        };
    }
}
