package org.uet.dse.ocl2cypher.cypher;

import org.uet.dse.ocl2cypher.qcyp.ExpressionChecks;

import java.math.BigInteger;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;
import org.uet.dse.ocl2cypher.api.FrontendCompiler;
import org.uet.dse.ocl2cypher.core.CoreInvariant;
import org.uet.dse.ocl2cypher.diagnostics.SourceSpan;
import org.uet.dse.ocl2cypher.graph.GraphModel;
import org.uet.dse.ocl2cypher.qcyp.*;
import org.uet.dse.ocl2cypher.runtime.OclType;

class InvariantPipelineContractTest {
    @Test
    void repeatedPublicParametersAreSharedOnlyWhenTheirTypesAgree() {
        var span = SourceSpan.UNKNOWN;
        var condition = new QNode.QExpr.Parameter(span,
                new QNode.QParameter("p", OclType.BOOLEAN));
        var booleanBody = new QNode.QExpr.IfExpr(span, condition, condition,
                new QNode.QExpr.Constant(span, OclType.BOOLEAN, false), OclType.BOOLEAN);
        var booleanQuery = ExpressionChecks.invariant(booleanBody, null, null);
        var shared = Realization.realize(booleanQuery, new GraphModel("m"),
                CypherAst.Dialect.CYPHER_5);
        assertTrue(shared.isSuccess(), () -> shared.diagnostics().toString());
        assertEquals(1, shared.value().parameters().stream()
                .filter(parameter -> parameter.name().equals("p")).count());

        var integerBody = new QNode.QExpr.IfExpr(span, condition,
                new QNode.QExpr.Parameter(span, new QNode.QParameter("p", OclType.INTEGER)),
                new QNode.QExpr.Constant(span, OclType.INTEGER, BigInteger.ONE), OclType.INTEGER);
        var integerQuery = ExpressionChecks.invariant(integerBody, null, null);
        var rejected = Realization.realize(integerQuery, new GraphModel("m"),
                CypherAst.Dialect.CYPHER_5);
        assertTrue(rejected.isFailure());
        assertEquals("R_PARAMETER_COLLISION", rejected.primaryDiagnostic().code());
    }


    @Test
    void publicCompilerExposesOnlyInvariantEntryPoints() {
        assertEquals(java.util.Set.of("compile"), java.util.Arrays.stream(
                FrontendCompiler.class.getDeclaredMethods())
                .filter(method -> java.lang.reflect.Modifier.isPublic(method.getModifiers()))
                .map(java.lang.reflect.Method::getName).collect(java.util.stream.Collectors.toSet()));
        assertEquals(java.util.Set.of(CoreInvariant.class), java.util.Arrays.stream(
                QCypTranslator.class.getDeclaredMethods())
                .filter(method -> method.getName().equals("translate"))
                .filter(method -> java.lang.reflect.Modifier.isPublic(method.getModifiers()))
                .map(method -> method.getParameterTypes()[0]).collect(java.util.stream.Collectors.toSet()));
    }
}
