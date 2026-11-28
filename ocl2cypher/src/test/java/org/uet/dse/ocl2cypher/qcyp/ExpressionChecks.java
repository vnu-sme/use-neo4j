package org.uet.dse.ocl2cypher.qcyp;

import java.util.List;
import org.uet.dse.ocl2cypher.api.FrontendCompiler;
import org.uet.dse.ocl2cypher.core.*;
import org.uet.dse.ocl2cypher.diagnostics.Result;
import org.uet.dse.ocl2cypher.diagnostics.SourceSpan;
import org.uet.dse.ocl2cypher.runtime.OclType;
import org.uet.dse.ocl2cypher.source.model.SchemaModel;
import org.uet.dse.ocl2cypher.source.omg.OmgAs;

/**
 * Test-only probes for subexpressions of invariants. All parsing, lowering and
 * translation go through the production invariant route; no VALUE API is kept.
 */
public final class ExpressionChecks {
    private ExpressionChecks() { }

    public record Request(String expression, String contextClassKey) {
        public static Request contextual(String expression, String contextClassKey) {
            return new Request(expression, contextClassKey);
        }

        public static Request contextless(String expression) {
            return new Request(expression, null);
        }
    }

    public record CoreExpression(String contextClassKey, CoreDeclaration selfVariable,
                                 CoreExpr body) { }

    public static Result<OmgAs.ExpressionInOcl> parse(Request request, SchemaModel schema) {
        String context = request.contextClassKey() == null
                ? schema.classes().iterator().next().key() : request.contextClassKey();
        return FrontendCompiler.compile("context " + context
                + " inv ExpressionProbe: (" + request.expression() + ").oclIsUndefined()", schema)
                .bind(documents -> {
                    var specification = documents.get(0).constraints.get(0).specification;
                    var operation = (OmgAs.OperationCallExp) specification.bodyExpression;
                    return Result.success(new OmgAs.ExpressionInOcl(operation.source.span,
                            operation.source, request.contextClassKey() == null
                                    ? null : specification.contextVariable));
                });
    }

    public static Result<CoreExpression> lower(SchemaModel schema,
                                              OmgAs.ExpressionInOcl expression) {
        var span = expression.span;
        String context = expression.contextVariable == null
                ? schema.classes().iterator().next().key()
                : expression.contextVariable.type.className();
        var self = expression.contextVariable == null
                ? new OmgAs.Variable(span, "self", OclType.clazz(context), null)
                : expression.contextVariable;
        var binding = new OmgAs.Variable(span, "__expressionProbe",
                expression.bodyExpression.type, expression.bodyExpression);
        var predicate = new OmgAs.LetExp(span, binding,
                new OmgAs.BooleanLiteralExp(span, true));
        var constraint = new OmgAs.Constraint("ExpressionProbe", context,
                new OmgAs.ExpressionInOcl(span, predicate, self));
        var document = new OmgAs.OmgDocument(span, context, List.of(constraint));
        return CoreLowering.lower(schema, document, constraint).bind(invariant ->
                Result.success(new CoreExpression(expression.contextVariable == null
                        ? null : context, expression.contextVariable == null
                        ? null : invariant.selfVariable(), ((CoreExpr.Let) invariant.body()).value)));
    }

    public static Result<QQuery> translate(CoreExpression expression) {
        String context = expression.contextClassKey() == null
                ? "ExpressionProbe" : expression.contextClassKey();
        CoreDeclaration self = expression.selfVariable() == null
                ? self(context) : expression.selfVariable();
        var predicate = new CoreExpr.Unary(expression.body().span,
                CoreExpr.UnaryOp.OCL_IS_UNDEFINED, expression.body(), OclType.BOOLEAN);
        return translate(new CoreInvariant("ExpressionProbe", context,
                self, predicate));
    }

    public static Result<QQuery> translate(CoreInvariant invariant) {
        var result = QCypTranslator.translate(invariant);
        if (result.isSuccess()) {
            var errors = QValidator.validate(result.value());
            if (!errors.isEmpty()) throw new AssertionError("Q postcondition: " + errors);
        }
        return result;
    }

    public static QNode.QExpr expression(QQuery query) {
        return ((QNode.QExpr.Unary) query.expressionBody()).operand;
    }

    /** Put a hand-built node under a Boolean predicate for validator/renderer tests. */
    public static QQuery invariant(QNode.QExpr expression, String context,
                                   CoreDeclaration self) {
        if (context == null) context = "ExpressionProbe";
        if (self == null) self = self(context);
        QNode.QExpr predicate = new QNode.QExpr.Unary(expression.span,
                CoreExpr.UnaryOp.OCL_IS_UNDEFINED, expression, OclType.BOOLEAN);
        return new QQuery(predicate, context, self);
    }

    public static CoreInvariant invariant(CoreExpression expression, SchemaModel schema) {
        String context = expression.contextClassKey() == null
                ? (schema == null ? "ExpressionProbe" : schema.classes().iterator().next().key())
                : expression.contextClassKey();
        CoreDeclaration self = expression.selfVariable() == null
                ? self(context) : expression.selfVariable();
        return new CoreInvariant("ExpressionProbe", context, self,
                new CoreExpr.Unary(expression.body().span, CoreExpr.UnaryOp.OCL_IS_UNDEFINED,
                        expression.body(), OclType.BOOLEAN));
    }

    private static CoreDeclaration self(String context) {
        return new CoreDeclaration(1_000_000, "self", CoreDeclaration.Kind.SELF,
                OclType.clazz(context));
    }
}
