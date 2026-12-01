package org.uet.dse.ocl2cypher.qcyp;

import java.util.LinkedHashMap;
import java.util.Map;
import org.uet.dse.ocl2cypher.core.CoreDeclaration;
import org.uet.dse.ocl2cypher.core.CoreExpr;
import org.uet.dse.ocl2cypher.runtime.OclType;

/**
 * Scope-preserving optimizations from {@code Q} to {@code Q_opt}.
 *
 * <p>The first deliberately small pass shares an identical to-one navigation
 * occurring in both operands of a binary expression.  It introduces a typed
 * Q {@code Let}; consequently realization serializes the navigation once and
 * both occurrences read the same bound value.  Candidate discovery never
 * crosses a lexical binder, a conditional branch, a fold, or a materialized
 * plan.  This makes the rewrite local and prevents capture or speculative
 * evaluation across a semantic boundary.
 */
public final class QOptimizer extends QRewriter {
    private int nextDeclarationId;

    private QOptimizer(int nextDeclarationId) {
        this.nextDeclarationId = nextDeclarationId;
    }

    /** Optimize a well-formed query while preserving all root contracts. */
    public static QQuery optimize(QQuery query) {
        if (query == null) throw new IllegalArgumentException("Q query is required");
        QOptimizer optimizer = new QOptimizer(maxDeclarationId(query) + 1);
        QNode.QExpr expression = optimizer.expression(query.expressionBody());
        return expression == query.expressionBody() ? query
                : new QQuery(expression, query.contextClassKey(), query.selfVariable());
    }

    @Override
    public QNode.QExpr expression(QNode.QExpr expression) {
        // Match isUnique before rewriting children: its two operands share one
        // plan object, and rewriting each occurrence separately would give them
        // different fresh binders, so the pattern would no longer be recognised.
        if (expression instanceof QNode.QExpr.Binary binary) {
            QNode.QExpr.Materialize images = isUniqueImages(binary);
            if (images != null) return shareIsUniqueImages(binary, expression(images));
        }
        QNode.QExpr result = super.expression(expression);
        return result instanceof QNode.QExpr.Binary binary
                ? shareNavigationAcrossOperands(binary) : result;
    }

    private QNode.QExpr shareNavigationAcrossOperands(QNode.QExpr.Binary binary) {
        Map<String, QNode.QExpr.NavigateOne> left = new LinkedHashMap<>();
        Map<String, QNode.QExpr.NavigateOne> right = new LinkedHashMap<>();
        collectLocalNavigations(binary.left, left);
        collectLocalNavigations(binary.right, right);

        String selected = null;
        for (String key : left.keySet()) {
            if (right.containsKey(key) && (selected == null || key.length() > selected.length())) {
                selected = key;
            }
        }
        if (selected == null) return binary;

        QNode.QExpr.NavigateOne value = left.get(selected);
        CoreDeclaration binder = new CoreDeclaration(nextDeclarationId++,
                "qSharedNavigation", CoreDeclaration.Kind.LET, value.type);
        QNode.QExpr variable = new QNode.QExpr.Variable(value.span, binder);
        QRewriter replacement = localReplacement(selected, variable);
        QNode.QExpr newLeft = replacement.expression(binary.left);
        QNode.QExpr newRight = replacement.expression(binary.right);
        QNode.QExpr body = new QNode.QExpr.Binary(binary.span, binary.operator,
                newLeft, newRight, binary.type);
        return new QNode.QExpr.Let(binary.span, binder, value, body);
    }

    /**
     * The projected Bag {@code B} of the isUnique cardinality pattern
     * {@code size(B) = size(B->asSet())}, or {@code null} when absent.
     */
    private static QNode.QExpr.Materialize isUniqueImages(QNode.QExpr.Binary binary) {
        if (binary.operator == CoreExpr.BinaryOp.VALUE_EQUAL
                && binary.left instanceof QNode.QExpr.Unary leftSize
                && binary.right instanceof QNode.QExpr.Unary rightSize
                && leftSize.operator == CoreExpr.UnaryOp.COLLECTION_SIZE
                && rightSize.operator == CoreExpr.UnaryOp.COLLECTION_SIZE
                && leftSize.operand instanceof QNode.QExpr.Materialize allImages
                && rightSize.operand instanceof QNode.QExpr.Materialize distinctImages
                && distinctImages.plan instanceof QNode.QPlan.Distinct distinct
                && QKeys.structuralKey(allImages.plan)
                        .equals(QKeys.structuralKey(distinct.source))) {
            return allImages;
        }
        return null;
    }

    /**
     * Canonicalize the isUnique cardinality pattern so its projected Bag is
     * evaluated once and its iterator declaration has exactly one owner.
     */
    private QNode.QExpr shareIsUniqueImages(QNode.QExpr.Binary binary, QNode.QExpr images) {
        CoreDeclaration binder = new CoreDeclaration(nextDeclarationId++,
                "__oclIsUniqueImages", CoreDeclaration.Kind.LET, images.type);
        QNode.QExpr variable = new QNode.QExpr.Variable(binary.span, binder);
        QNode.QExpr sharedLeftSize = new QNode.QExpr.Unary(binary.span,
                CoreExpr.UnaryOp.COLLECTION_SIZE, variable, OclType.INTEGER);
        QNode.QPlan distinctFromVariable = new QNode.QPlan.Distinct(binary.span,
                new QNode.QPlan.FromCollection(binary.span, variable));
        QNode.QExpr sharedRightSize = new QNode.QExpr.Unary(binary.span,
                CoreExpr.UnaryOp.COLLECTION_SIZE,
                new QNode.QExpr.Materialize(binary.span, distinctFromVariable),
                OclType.INTEGER);
        QNode.QExpr comparison = new QNode.QExpr.Binary(binary.span, binary.operator,
                sharedLeftSize, sharedRightSize, binary.type);
        return new QNode.QExpr.Let(binary.span, binder, images, comparison);
    }

    private static boolean isLocal(QNode.QExpr expression) {
        return !(expression instanceof QNode.QExpr.Let
                || expression instanceof QNode.QExpr.IfExpr
                || expression instanceof QNode.QExpr.Exists3
                || expression instanceof QNode.QExpr.ForAll3
                || expression instanceof QNode.QExpr.Materialize);
    }

    /** Candidate collection stays inside the current lexical/evaluation region. */
    private static void collectLocalNavigations(QNode.QExpr expression,
            Map<String, QNode.QExpr.NavigateOne> out) {
        if (!isLocal(expression)) return;
        if (expression instanceof QNode.QExpr.NavigateOne navigation) {
            out.putIfAbsent(QKeys.structuralKey(navigation), navigation);
        }
        for (QNode child : expression.children()) {
            if (child instanceof QNode.QExpr value) collectLocalNavigations(value, out);
        }
    }

    private static QRewriter localReplacement(String key, QNode.QExpr variable) {
        return new QRewriter() {
            @Override public QNode.QExpr expression(QNode.QExpr expression) {
                if (!isLocal(expression)) return expression;
                if (expression instanceof QNode.QExpr.NavigateOne navigation
                        && QKeys.structuralKey(navigation).equals(key)) return variable;
                return super.expression(expression);
            }
        };
    }

    private static int maxDeclarationId(QQuery query) {
        return max(query.selfVariable().id(), query.expressionBody());
    }

    private static int max(int current, QNode node) {
        CoreDeclaration declaration = switch (node) {
            case QNode.QExpr.Variable x -> x.declaration;
            case QNode.QExpr.Let x -> x.binder;
            case QNode.QExpr.Exists3 x -> x.iterator;
            case QNode.QExpr.ForAll3 x -> x.iterator;
            case QNode.QPlan.ScanClass x -> x.variable;
            case QNode.QPlan.Filter x -> x.iterator;
            case QNode.QPlan.Collect x -> x.iterator;
            case QNode.QPlan.PlanLet x -> x.binder;
            default -> null;
        };
        if (declaration != null) current = Math.max(current, declaration.id());
        for (QNode child : node.children()) current = max(current, child);
        return current;
    }
}
