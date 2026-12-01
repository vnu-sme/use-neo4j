package org.uet.dse.ocl2cypher.cypher;

import org.uet.dse.ocl2cypher.qcyp.ExpressionChecks;

import org.uet.dse.ocl2cypher.support.CapabilityEvidence;
import org.uet.dse.ocl2cypher.support.TestPipeline;

import java.math.BigInteger;
import java.util.List;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.Test;
import org.uet.dse.ocl2cypher.qcyp.ExpressionChecks.Request;
import org.uet.dse.ocl2cypher.graph.GraphBuilder;
import org.uet.dse.ocl2cypher.graph.GraphModel;
import org.uet.dse.ocl2cypher.qcyp.QQuery;
import org.uet.dse.ocl2cypher.runtime.OclType;
import org.uet.dse.ocl2cypher.runtime.OclValue;
import org.uet.dse.ocl2cypher.source.model.SchemaModel;
import org.uet.dse.ocl2cypher.source.model.Snapshot;
import org.uet.dse.ocl2cypher.source.model.UmlAttribute;
import org.uet.dse.ocl2cypher.source.model.UmlClass;

import static org.junit.jupiter.api.Assertions.*;
import static org.uet.dse.ocl2cypher.cypher.CypherAst.*;

/** R-4 structural postconditions checked independently on production artifacts. */
class R4WellFormednessRefinementTest {

    @Test
    void everySuccessfullyConstructedCapabilityArtifactIsWellFormedBeforePostValidation() {
        SchemaModel schema = SchemaModel.builder("r4")
                .clazz(UmlClass.of("Person"))
                .attribute(UmlAttribute.of("Person", "age", OclType.INTEGER))
                .build();
        Snapshot snapshot = Snapshot.builder().object("p", "Person")
                .attribute("p", "age", new OclValue.IntegerValue(BigInteger.valueOf(20)))
                .build();
        GraphModel graph = GraphBuilder.build(schema, snapshot).value().graph();
        AtomicInteger successfulArtifacts = new AtomicInteger();

        CapabilityEvidence.entries().entrySet().stream()
                .filter(entry -> entry.getValue().admitted())
                .sorted(java.util.Map.Entry.comparingByKey())
                .forEach(entry -> {
                    String witness = entry.getValue().surfaceWitness();
                    QQuery violation = violationQuery("context Person inv R4_"
                            + entry.getKey().name() + ": " + witness, schema, snapshot);
                    QQuery value = valueQuery(witness, schema);
                    verifyConstruction(violation, graph, entry.getKey() + " invariant",
                            successfulArtifacts);
                    verifyConstruction(value, graph, entry.getKey() + " value",
                            successfulArtifacts);
                });

        assertTrue(successfulArtifacts.get() >= 60,
                "constructor corpus unexpectedly small: " + successfulArtifacts.get());
    }

    @Test
    void resultContractsAreShapeExactAndViolationIdsHaveNoBottomChannel() {
        SchemaModel schema = SchemaModel.builder("r4")
                .clazz(UmlClass.of("Person")).build();
        GeneratedArtifact artifact = TestPipeline.compile("context Person inv Always: true",
                schema, Snapshot.builder().object("p", "Person").build()).artifact();
        assertEquals(ResultShape.IDS, artifact.contract().shape());
        assertEquals("StableObjectId", artifact.contract().elementTypeTag());
        assertNull(artifact.contract().wholeBottomTag());
        assertDoesNotThrow(() -> CypherAstWellFormednessValidator.validate(artifact));

        assertRejected(contractArtifact(
                new ResultContract(ResultShape.IDS, "result", "StableObjectId",
                        true, CypherArtifacts.OCL_BOTTOM)));
        assertRejected(contractArtifact(
                new ResultContract(ResultShape.SCALAR, "result", "Boolean",
                        false, null)));
        assertRejected(contractArtifact(
                new ResultContract(ResultShape.SET, "result", "Set<Integer>",
                        true, null)));
        assertRejected(contractArtifact(
                new ResultContract(ResultShape.BAG, "result", "Set<Integer>",
                        false, CypherArtifacts.OCL_BOTTOM)));
    }

    @Test
    void validatorRejectsMalformedBinderLiteralComprehensionAndPatternProducts() {
        assertRejected(scalarArtifact(new ListComprehension("x", new ListExpr(List.of()),
                null, null)));
        assertRejected(scalarArtifact(new CaseExpr(List.of(), new BooleanLiteral(true))));
        assertRejected(scalarArtifact(new IntegerLiteral(null)));

        Pattern empty = new Pattern(List.of());
        CypherQuery query = new CypherQuery(List.of(new MatchClause(empty, null),
                new ReturnClause(false, List.of(new ProjectionItem(
                        new BooleanLiteral(true), "result")))), true);
        assertRejected(new GeneratedArtifact(Dialect.CYPHER_5, query,
                new ResultContract(ResultShape.SCALAR, "result", "Boolean3", false, null),
                List.of()));

        assertRejected(new GeneratedArtifact(Dialect.CYPHER_5,
                new CypherQuery(List.of(new UnwindClause(new ListExpr(List.of()), ""),
                        new ReturnClause(false, List.of(new ProjectionItem(
                                new BooleanLiteral(true), "result")))), true),
                new ResultContract(ResultShape.SCALAR, "result", "Boolean3", false, null),
                List.of()));
    }

    private static void verifyConstruction(QQuery query, GraphModel graph, String label,
                                           AtomicInteger successCount) {
        var constructed = Realization.realize(query, graph, Dialect.CYPHER_5);
        if (constructed.isFailure()) return;
        successCount.incrementAndGet();
        assertDoesNotThrow(() -> CypherAstWellFormednessValidator.validate(constructed.value()),
                label);
    }

    private static QQuery violationQuery(String source, SchemaModel schema, Snapshot snapshot) {
        return TestPipeline.compile(source, schema, snapshot).query();
    }

    private static QQuery valueQuery(String source, SchemaModel schema) {
        var frontend = ExpressionChecks.parse(
                Request.contextual(source, "Person"), schema);
        assertTrue(frontend.isSuccess(), () -> frontend.diagnostics().toString());
        var core = ExpressionChecks.lower(schema, frontend.value());
        assertTrue(core.isSuccess(), () -> core.diagnostics().toString());
        var query = ExpressionChecks.translate(core.value());
        assertTrue(query.isSuccess(), () -> query.diagnostics().toString());
        return query.value();
    }

    private static GeneratedArtifact scalarArtifact(CypherExpr expression) {
        CypherQuery query = new CypherQuery(List.of(new ReturnClause(false,
                List.of(new ProjectionItem(expression, "result")))), true);
        return new GeneratedArtifact(Dialect.CYPHER_5, query,
                new ResultContract(ResultShape.SCALAR, "result", "Boolean3", false, null),
                List.of());
    }

    private static GeneratedArtifact contractArtifact(ResultContract contract) {
        CypherQuery query = new CypherQuery(List.of(new ReturnClause(false,
                List.of(new ProjectionItem(new BooleanLiteral(true), "result")))), true);
        return new GeneratedArtifact(Dialect.CYPHER_5, query, contract, List.of());
    }

    private static void assertRejected(GeneratedArtifact artifact) {
        IllegalArgumentException error = assertThrows(IllegalArgumentException.class,
                () -> CypherAstWellFormednessValidator.validate(artifact));
        assertTrue(error.getMessage().startsWith("R_TARGET_WF:"), error.getMessage());
    }
}
