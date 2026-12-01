package org.uet.dse.ocl2cypher.caseStudy;

import org.uet.dse.ocl2cypher.execution.Neo4jTestSupport;

import org.uet.dse.ocl2cypher.source.model.SnapshotObserver;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.nio.file.Path;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;
import java.util.stream.Stream;
import org.junit.jupiter.api.DynamicTest;
import org.junit.jupiter.api.TestFactory;
import org.junit.jupiter.api.parallel.Execution;
import org.junit.jupiter.api.parallel.ExecutionMode;
import org.uet.dse.ocl2cypher.api.CoreOracle;
import org.uet.dse.ocl2cypher.cypher.Neo4jCypherParserGate;
import org.uet.dse.ocl2cypher.cypher.Serializer;
import org.uet.dse.ocl2cypher.qcyp.QInterpreter;
import org.uet.dse.ocl2cypher.source.model.SchemaModel;
import org.uet.dse.ocl2cypher.source.model.Snapshot;
import org.uet.dse.ocl2cypher.support.TestPipeline;

/**
 * Medical-domain oracle replay. Every expected set is read from the CSV before
 * either evaluator or generated Cypher is invoked.
 */
@Execution(ExecutionMode.SAME_THREAD)
class MedicalInvariantReplayTest {
    private static final Path BASE = Path.of("..", "example", "medical");
    static final int CASES = 36;

    @TestFactory
    Stream<DynamicTest> medicalSourceCoreQAndCypherStructure() throws Exception {
        return cases(false, null);
    }

    static Stream<DynamicTest> cases(boolean live,
            Neo4jTestSupport.SharedGraph shared) throws Exception {
        CarRentalFixture.Executable sourceFixture = CarRentalFixture.read(
                BASE.resolve("medical.use"), BASE.resolve("medical.soil")).toExecutable();
        SchemaModel schema = live ? sourceFixture.inNamespace(shared.namespace()).schema()
                : sourceFixture.schema();
        Snapshot snapshot = sourceFixture.snapshot();

        var specs = CaseStudyReplayer.loadInvariants(BASE.resolve("invariants.ocl"));
        Map<String, Set<String>> expected = ExpectedViolations.read(
                BASE.resolve("expected-violations.csv"));
        assertEquals(CASES, specs.size());
        assertEquals(new ArrayList<>(expected.keySet()), specs.stream()
                .map(spec -> spec.context() + "::" + spec.name()).toList());

        return specs.stream().map(spec -> {
            String key = spec.context() + "::" + spec.name();
            return DynamicTest.dynamicTest((live ? "NEO4J/" : "LOCAL/") + key, () -> {
                if (live) {
                    Neo4jTestSupport.assumeEnabled("OCL2CYPHER_RUN_MEDICAL_E2E");
                }
                var context = SnapshotObserver.objectsOfClass(snapshot, schema, spec.context());
                assertFalse(context.isEmpty(), "empty context would make the case vacuous");
                assertTrue(context.containsAll(expected.get(key)),
                        "expected IDs must belong to the invariant context");

                assertEquals(expected.get(key), new HashSet<>(CoreOracle.violationsOclEq(
                        spec.source(), schema, snapshot)), "source oracle: " + key);

                var pipeline = TestPipeline.compile(spec.source(), schema, snapshot);
                var graph = pipeline.graph();
                var qIds = QInterpreter.violations(schema, graph, pipeline.core(),
                        pipeline.query());
                assertEquals(qIds.size(), new HashSet<>(qIds).size(),
                        "Q returned duplicate IDs: " + key);
                assertEquals(expected.get(key), new HashSet<>(qIds), "Q oracle: " + key);

                var artifact = pipeline.artifact();
                String cypher = Serializer.cypherText(artifact);
                assertFalse(cypher.isBlank());
                assertTrue(cypher.length() < 20_000,
                        () -> key + " expanded to " + cypher.length() + " characters");
                Neo4jCypherParserGate.assertParses(cypher);

                if (live) {
                    System.out.println("Medical E2E START: " + key);
                    var executed = shared.execute(Serializer.serialize(artifact), graph);
                    assertTrue(executed.isSuccess(), () -> "Neo4j execution failed for " + key
                            + ": " + executed.diagnostics());
                    var actual = executed.value().violationIds();
                    assertEquals(actual.size(), new HashSet<>(actual).size(),
                            "Neo4j returned duplicate IDs: " + key);
                    assertEquals(expected.get(key), new HashSet<>(actual),
                            "Neo4j vs expected CSV: " + key);
                    System.out.println("Medical E2E PASS: " + key);
                }
            });
        });
    }
}
