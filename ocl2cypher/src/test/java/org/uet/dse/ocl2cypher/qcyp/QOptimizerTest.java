package org.uet.dse.ocl2cypher.qcyp;

import org.uet.dse.ocl2cypher.qcyp.ExpressionChecks;

import java.util.List;
import org.junit.jupiter.api.Test;
import org.uet.dse.ocl2cypher.core.CoreDeclaration;
import org.uet.dse.ocl2cypher.core.CoreExpr;
import org.uet.dse.ocl2cypher.diagnostics.SourceSpan;
import org.uet.dse.ocl2cypher.runtime.OclType;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertTrue;

class QOptimizerTest {
    private static final SourceSpan S = SourceSpan.UNKNOWN;

    @Test
    void freshNavigationBinderCannotCaptureAnOuterDeclarationUsedByQualifiers() {
        var self = new CoreDeclaration(1, "self", CoreDeclaration.Kind.SELF, OclType.clazz("Branch"));
        var outer = new CoreDeclaration(900, "key", CoreDeclaration.Kind.LET, OclType.INTEGER);
        var source = new QNode.QExpr.Variable(S, self);
        var qualifier = new QNode.QExpr.Variable(S, outer);
        var navigation = new QNode.QExpr.NavigateOne(S, source, "BranchManager", "manager",
                List.of(qualifier), OclType.clazz("Employee"));
        var body = new QNode.QExpr.Binary(S, CoreExpr.BinaryOp.VALUE_EQUAL,
                navigation, navigation, OclType.BOOLEAN);
        var root = new QNode.QExpr.Let(S, outer,
                new QNode.QExpr.Constant(S, OclType.INTEGER, java.math.BigInteger.ONE), body);
        var query = new QQuery(root, "Branch", self);

        var optimized = QOptimizer.optimize(query);
        var outerLet = (QNode.QExpr.Let) optimized.expressionBody();
        var shared = (QNode.QExpr.Let) outerLet.body;
        assertSame(outer, outerLet.binder);
        assertEquals(901, shared.binder.id());
        assertSame(qualifier, ((QNode.QExpr.NavigateOne) shared.value).qualifiers.get(0));
        assertTrue(QValidator.validate(optimized).isEmpty(),
                () -> QValidator.validate(optimized).toString());
    }

    @Test
    void referenceCountingPreservesIdentityAndOccurrencesThroughPlans() {
        var declaration = new CoreDeclaration(9, "x", CoreDeclaration.Kind.LET, OclType.INTEGER);
        var sameId = new CoreDeclaration(9, "x", CoreDeclaration.Kind.LET, OclType.INTEGER);
        var variable = new QNode.QExpr.Variable(S, declaration);
        var bag = new QNode.QExpr.CollectionLiteral(S, CoreExpr.CollectionKind.BAG,
                List.of(variable, variable, variable), OclType.bag(OclType.INTEGER));
        var plan = new QNode.QPlan.FromCollection(S, bag);

        assertEquals(2, QNode.referenceCount(plan, declaration));
        assertEquals(0, QNode.referenceCount(plan, sameId));
        assertEquals(1, QNode.referenceCount(variable, declaration));
    }

    @Test
    void rewritingAChildPreservesItsBinderAndScope() {
        var declaration = new CoreDeclaration(9, "x", CoreDeclaration.Kind.LET, OclType.INTEGER);
        var one = new QNode.QExpr.Constant(S, OclType.INTEGER, java.math.BigInteger.ONE);
        var two = new QNode.QExpr.Constant(S, OclType.INTEGER, java.math.BigInteger.TWO);
        var variable = new QNode.QExpr.Variable(S, declaration);
        var original = new QNode.QExpr.Let(S, declaration, one, variable);
        var rewriter = new QRewriter() {
            @Override public QNode.QExpr expression(QNode.QExpr expression) {
                return expression == one ? two : super.expression(expression);
            }
        };

        var rewritten = (QNode.QExpr.Let) rewriter.expression(original);
        assertSame(declaration, rewritten.binder);
        assertSame(variable, rewritten.body);
        assertSame(two, rewritten.value);
        var query = ExpressionChecks.invariant(rewritten, null, null);
        assertTrue(QValidator.validate(query).isEmpty());
    }

    @Test
    void sharesRepeatedNavigationWithOneFreshTypedLet() {
        CoreDeclaration self = new CoreDeclaration(
                1, "self", CoreDeclaration.Kind.SELF, OclType.clazz("Branch"));
        QNode.QExpr source = new QNode.QExpr.Variable(S, self);
        QNode.QExpr first = navigation(source);
        QNode.QExpr second = navigation(source);
        QNode.QExpr body = new QNode.QExpr.Binary(S, CoreExpr.BinaryOp.VALUE_EQUAL,
                first, second, OclType.BOOLEAN);
        QQuery query = new QQuery(body, "Branch", self);

        QQuery optimized = QOptimizer.optimize(query);
        assertTrue(optimized.expressionBody() instanceof QNode.QExpr.Let);
        QNode.QExpr.Let let = (QNode.QExpr.Let) optimized.expressionBody();
        assertEquals(OclType.clazz("Employee"), let.binder.type());
        assertEquals(CoreDeclaration.Kind.LET, let.binder.kind());
        assertEquals(2, let.binder.id());
        assertEquals(1, navigationCount(optimized.expressionBody()));
        assertTrue(QValidator.validate(optimized).isEmpty(),
                () -> QValidator.validate(optimized).toString());
        assertEquals(QKeys.structuralKey(optimized.expressionBody()),
                QKeys.structuralKey(QOptimizer.optimize(optimized).expressionBody()),
                "Q optimization must be idempotent");
    }

    private static QNode.QExpr navigation(QNode.QExpr source) {
        return new QNode.QExpr.NavigateOne(S, source, "BranchManager",
                "manager", List.of(), OclType.clazz("Employee"));
    }

    private static int navigationCount(QNode.QExpr expression) {
        if (expression instanceof QNode.QExpr.NavigateOne x) {
            int count = 1 + navigationCount(x.source);
            for (QNode.QExpr qualifier : x.qualifiers) count += navigationCount(qualifier);
            return count;
        }
        if (expression instanceof QNode.QExpr.Let x) {
            return navigationCount(x.value) + navigationCount(x.body);
        }
        if (expression instanceof QNode.QExpr.Binary x) {
            return navigationCount(x.left) + navigationCount(x.right);
        }
        if (expression instanceof QNode.QExpr.ReadAttribute x) return navigationCount(x.source);
        if (expression instanceof QNode.QExpr.Unary x) return navigationCount(x.operand);
        if (expression instanceof QNode.QExpr.Coerce x) return navigationCount(x.source);
        return 0;
    }

    @Test
    void stringLiteralsThatImitateKeySyntaxDoNotMergeDifferentNavigations() {
        var self = new CoreDeclaration(1, "self", CoreDeclaration.Kind.SELF, OclType.clazz("C"));
        var source = new QNode.QExpr.Variable(S, self);
        var condition = new QNode.QExpr.Constant(S, OclType.BOOLEAN, Boolean.TRUE);
        String keyOfEmpty = QKeys.structuralKey(string(""));
        String imitation = keyOfEmpty.substring(0, keyOfEmpty.length() - 1);
        var first = new QNode.QExpr.IfExpr(S, condition, string("a"),
                string("b)," + imitation + "z"), OclType.STRING);
        var second = new QNode.QExpr.IfExpr(S, condition, string("a)," + imitation + "b"),
                string("z"), OclType.STRING);
        var left = new QNode.QExpr.NavigateOne(S, source, "A", "r", List.of(first),
                OclType.clazz("D"));
        var right = new QNode.QExpr.NavigateOne(S, source, "A", "r", List.of(second),
                OclType.clazz("D"));
        var body = new QNode.QExpr.Binary(S, CoreExpr.BinaryOp.VALUE_EQUAL, left, right,
                OclType.BOOLEAN);

        assertTrue(!QKeys.structuralKey(first).equals(QKeys.structuralKey(second)));
        assertSame(body, QOptimizer.optimize(new QQuery(body, "C", self)).expressionBody(),
                "different qualifiers must not be shared as one navigation");
    }

    @Test
    void isUniqueSharesItsImagesEvenWhenTheBodyRepeatsANavigation() {
        var self = new CoreDeclaration(1, "self", CoreDeclaration.Kind.SELF, OclType.clazz("C"));
        var item = new CoreDeclaration(2, "i", CoreDeclaration.Kind.ITERATOR, OclType.clazz("D"));
        CoreExpr items = new CoreExpr.Navigation(S, CoreExpr.NavKind.TO_MANY,
                new CoreExpr.Variable(S, self), "A", "items", List.of(),
                OclType.set(OclType.clazz("D")));
        CoreExpr owner = new CoreExpr.Navigation(S, CoreExpr.NavKind.TO_ONE,
                new CoreExpr.Variable(S, item), "B", "owner", List.of(), OclType.clazz("C"));
        CoreExpr body = new CoreExpr.Binary(S, CoreExpr.BinaryOp.VALUE_EQUAL, owner, owner,
                OclType.BOOLEAN);
        CoreExpr unique = new CoreExpr.Iterator(S, CoreExpr.IteratorKind.IS_UNIQUE, items,
                item, body, OclType.BOOLEAN);

        var query = QCypTranslator.translate(
                new org.uet.dse.ocl2cypher.core.CoreInvariant("inv", "C", self, unique)).value();
        assertTrue(query.expressionBody() instanceof QNode.QExpr.Let root
                && root.binder.name().equals("__oclIsUniqueImages"),
                "the projected Bag must be bound once by the isUnique Let");
        assertTrue(QValidator.validate(query).isEmpty(), () -> QValidator.validate(query).toString());
    }

    private static QNode.QExpr string(String value) {
        return new QNode.QExpr.Constant(S, OclType.STRING, value);
    }
}
