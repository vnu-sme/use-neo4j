package org.uet.dse.ocl2cypher.qcyp;

/** Deterministic, recursive normalization pass for Q_CYP. */
public final class NormQ {
    private NormQ() {
    }

    /** Normalize the unique query body while preserving every root contract field. */
    public static QQuery normalize(QQuery query) {
        if (query == null) throw new IllegalArgumentException("Q query is required");
        QNode.QExpr expression = normalizeExpr(query.expressionBody());
        return expression == query.expressionBody() ? query
                : new QQuery(expression, query.contextClassKey(), query.selfVariable());
    }

    public static QNode.QExpr normalizeExpr(QNode.QExpr expression) {
        return NORMALIZER.expression(expression);
    }

    public static QNode.QPlan normalizePlan(QNode.QPlan plan) {
        return NORMALIZER.plan(plan);
    }

    private static final QRewriter NORMALIZER = new QRewriter() {
        @Override public QNode.QExpr expression(QNode.QExpr expression) {
            QNode.QExpr e = super.expression(expression);
            if (e instanceof QNode.QExpr.IncludesFamily x) {
                org.uet.dse.ocl2cypher.core.CoreExpr.BinaryOp op = switch (x.includesKind) {
                    case INCLUDES -> org.uet.dse.ocl2cypher.core.CoreExpr.BinaryOp.COLLECTION_INCLUDES;
                    case EXCLUDES -> org.uet.dse.ocl2cypher.core.CoreExpr.BinaryOp.COLLECTION_EXCLUDES;
                    case INCLUDES_ALL -> org.uet.dse.ocl2cypher.core.CoreExpr.BinaryOp.COLLECTION_INCLUDES_ALL;
                    case EXCLUDES_ALL -> org.uet.dse.ocl2cypher.core.CoreExpr.BinaryOp.COLLECTION_EXCLUDES_ALL;
                    default -> throw new IllegalArgumentException(
                            "not an includes-family constructor: " + x.includesKind);
                };
                return new QNode.QExpr.Binary(x.span, op, x.source,
                        x.element, x.type);
            }
            if (e instanceof QNode.QExpr.CountFamily x) {
                QNode.QExpr source = x.source;
                return switch (x.countKind) {
                    case SIZE -> new QNode.QExpr.Unary(x.span,
                            org.uet.dse.ocl2cypher.core.CoreExpr.UnaryOp.COLLECTION_SIZE,
                            source, x.type);
                    case IS_EMPTY -> new QNode.QExpr.Unary(x.span,
                            org.uet.dse.ocl2cypher.core.CoreExpr.UnaryOp.COLLECTION_IS_EMPTY,
                            source, x.type);
                    case NOT_EMPTY -> new QNode.QExpr.Unary(x.span,
                            org.uet.dse.ocl2cypher.core.CoreExpr.UnaryOp.COLLECTION_NOT_EMPTY,
                            source, x.type);
                    case SUM -> new QNode.QExpr.Unary(x.span,
                            org.uet.dse.ocl2cypher.core.CoreExpr.UnaryOp.COLLECTION_SUM,
                            source, x.type);
                    case COUNT -> new QNode.QExpr.Binary(x.span,
                            org.uet.dse.ocl2cypher.core.CoreExpr.BinaryOp.COLLECTION_COUNT,
                            source, x.element, x.type);
                    default -> throw new IllegalArgumentException(
                            "not a count-family constructor: " + x.countKind);
                };
            }
            if (e instanceof QNode.QExpr.SetAlgebra x) {
                return new QNode.QExpr.Binary(x.span, x.operator,
                        x.left, x.right, x.type);
            }
            return e;
        }
    };

    /** Deterministic semantic-tree key used by normalization/property tests and traces. */
    public static String structuralKey(QNode.QExpr expression) {
        StringBuilder out = new StringBuilder();
        appendExpr(out, expression);
        return out.toString();
    }

    /** Deterministic semantic-tree key for occurrence plans. */
    public static String structuralKey(QNode.QPlan plan) {
        StringBuilder out = new StringBuilder();
        appendPlan(out, plan);
        return out.toString();
    }

    private static void appendExpr(StringBuilder out, QNode.QExpr e) {
        out.append(e.kind()).append('<').append(e.type).append('>');
        if (e instanceof QNode.QExpr.Variable x) {
            out.append('#').append(x.declaration.id());
        } else if (e instanceof QNode.QExpr.Parameter x) {
            out.append('(').append(x.parameter.name()).append(')');
        } else if (e instanceof QNode.QExpr.Bottom) {
            // kind and type are the complete structure
        } else if (e instanceof QNode.QExpr.Constant x) {
            out.append('(').append(x.literalValue.getClass().getName()).append(':')
                    .append(x.literalValue).append(')');
        } else if (e instanceof QNode.QExpr.Coerce x) {
            out.append('(').append(x.kind).append(',').append(x.sourceType).append(',');
            appendExpr(out, x.source);
            out.append(')');
        } else if (e instanceof QNode.QExpr.Let x) {
            out.append("(#").append(x.binder.id()).append(',');
            appendExpr(out, x.value);
            out.append(',');
            appendExpr(out, x.body);
            out.append(')');
        } else if (e instanceof QNode.QExpr.IfExpr x) {
            out.append('(');
            appendExpr(out, x.condition);
            out.append(',');
            appendExpr(out, x.thenExpr);
            out.append(',');
            appendExpr(out, x.elseExpr);
            out.append(')');
        } else if (e instanceof QNode.QExpr.ReadAttribute x) {
            out.append('(').append(x.ownerClassKey).append("::").append(x.attributeName)
                    .append(',');
            appendExpr(out, x.source);
            out.append(')');
        } else if (e instanceof QNode.QExpr.NavigateOne x) {
            out.append('(').append(x.associationKey).append(',').append(x.roleName)
                    .append(',').append(x.reverse).append(',').append(x.associationClass)
                    .append(',').append(x.viaAssociationClass).append(',');
            appendExpr(out, x.source);
            appendExprList(out, x.qualifiers);
            out.append(')');
        } else if (e instanceof QNode.QExpr.TypeTest x) {
            out.append('(').append(x.testKind).append(',').append(x.targetClassKey).append(',');
            appendExpr(out, x.source);
            out.append(')');
        } else if (e instanceof QNode.QExpr.TypeCast x) {
            out.append('(').append(x.targetClassKey).append(',');
            appendExpr(out, x.source);
            out.append(')');
        } else if (e instanceof QNode.QExpr.Unary x) {
            out.append('(').append(x.operator).append(',');
            appendExpr(out, x.operand);
            out.append(')');
        } else if (e instanceof QNode.QExpr.Binary x) {
            out.append('(').append(x.operator).append(',');
            appendExpr(out, x.left);
            out.append(',');
            appendExpr(out, x.right);
            out.append(')');
        } else if (e instanceof QNode.QExpr.Exists3 x) {
            appendFold(out, x.source, x.iterator.id(), x.predicate);
        } else if (e instanceof QNode.QExpr.ForAll3 x) {
            appendFold(out, x.source, x.iterator.id(), x.predicate);
        } else if (e instanceof QNode.QExpr.CollectionLiteral x) {
            appendExprList(out, x.elements);
        } else if (e instanceof QNode.QExpr.IncludesFamily x) {
            out.append('(').append(x.includesKind).append(',');
            appendExpr(out, x.source);
            out.append(',');
            appendExpr(out, x.element);
            out.append(')');
        } else if (e instanceof QNode.QExpr.CountFamily x) {
            out.append('(').append(x.countKind).append(',');
            appendExpr(out, x.source);
            if (x.element != null) {
                out.append(',');
                appendExpr(out, x.element);
            }
            out.append(')');
        } else if (e instanceof QNode.QExpr.SetAlgebra x) {
            out.append('(').append(x.operator).append(',');
            appendExpr(out, x.left);
            out.append(',');
            appendExpr(out, x.right);
            out.append(')');
        } else if (e instanceof QNode.QExpr.Materialize x) {
            out.append('(');
            appendPlan(out, x.plan);
            out.append(')');
        } else {
            throw new IllegalArgumentException("uncovered QExpr " + e.getClass().getName());
        }
    }

    private static void appendFold(StringBuilder out, QNode.QPlan source, long binderId,
                                   QNode.QExpr predicate) {
        out.append("(#").append(binderId).append(',');
        appendPlan(out, source);
        out.append(',');
        appendExpr(out, predicate);
        out.append(')');
    }

    private static void appendExprList(StringBuilder out,
                                       java.util.List<QNode.QExpr> expressions) {
        out.append('[');
        for (QNode.QExpr expression : expressions) {
            appendExpr(out, expression);
            out.append(';');
        }
        out.append(']');
    }

    private static void appendPlan(StringBuilder out, QNode.QPlan p) {
        out.append(p.kind()).append('<').append(p.type).append('>');
        if (p instanceof QNode.QPlan.FromCollection x) {
            out.append('(');
            appendExpr(out, x.collection);
            out.append(')');
        } else if (p instanceof QNode.QPlan.ScanClass x) {
            out.append('(').append(x.classKey).append(",#").append(x.variable.id()).append(')');
        } else if (p instanceof QNode.QPlan.NavigateMany x) {
            out.append('(').append(x.associationKey).append(',').append(x.roleName)
                    .append(',').append(x.reverse).append(',').append(x.associationClass)
                    .append(',').append(x.viaAssociationClass).append(',');
            appendExpr(out, x.source);
            appendExprList(out, x.qualifiers);
            out.append(')');
        } else if (p instanceof QNode.QPlan.Filter x) {
            out.append("(#").append(x.iterator.id()).append(',').append(x.isSelect).append(',');
            appendPlan(out, x.source);
            out.append(',');
            appendExpr(out, x.predicate);
            out.append(')');
        } else if (p instanceof QNode.QPlan.Collect x) {
            out.append("(#").append(x.iterator.id()).append(',');
            appendPlan(out, x.source);
            out.append(',');
            appendExpr(out, x.body);
            out.append(')');
        } else if (p instanceof QNode.QPlan.Distinct x) {
            out.append('(');
            appendPlan(out, x.source);
            out.append(')');
        } else if (p instanceof QNode.QPlan.PlanLet x) {
            out.append("(#").append(x.binder.id()).append(',');
            appendExpr(out, x.value);
            out.append(',');
            appendPlan(out, x.body);
            out.append(')');
        } else {
            throw new IllegalArgumentException("uncovered QPlan " + p.getClass().getName());
        }
    }

}
