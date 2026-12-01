package org.uet.dse.ocl2cypher.caseStudy;

import org.uet.dse.ocl2cypher.source.model.SnapshotObserver;

import org.uet.dse.ocl2cypher.cypher.Serializer;
import org.uet.dse.ocl2cypher.support.TestPipeline;

import java.nio.file.Path;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;
import java.util.stream.Stream;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import org.junit.jupiter.api.DynamicTest;
import org.junit.jupiter.api.TestFactory;
import org.uet.dse.ocl2cypher.api.CoreOracle;
import org.uet.dse.ocl2cypher.api.FrontendCompiler;

/**
 * Fixed expectations: a new rejection must fail, never silently become
 * coverage.
 */
class CarRentalInvariantReplayTest {

    private static final Path BASE = Path.of("..", "example", "carrental", "umlmm");

    @TestFactory
    Stream<DynamicTest> everyInvariantHasAnExplicitOutcome() throws Exception {
        return cases(false, null);
    }

    static Stream<DynamicTest> cases(boolean neo4j, org.uet.dse.ocl2cypher.execution.Neo4jTestSupport.SharedGraph shared) throws Exception {
        var fixture = CarRentalFixture.read(BASE.resolve("carrentalmodel.use"),
                BASE.resolve("carrental-experiment.soil")).toExecutable();
        var specs = CaseStudyReplayer.loadInvariants(BASE.resolve("invariants-extended.ocl"));
        Map<String, Set<String>> expected = ExpectedViolations.read(
                BASE.resolve("expected-violations-extended.csv"),
                Set.of("ALL_PASS", "NON_VACUOUS_MIXED"));
        assertEquals(25, specs.size());
        assertEquals(new ArrayList<>(expected.keySet()), specs.stream()
                .map(s -> s.context() + "::" + s.name()).toList());
        return specs.stream().map(spec -> {
            String key = spec.context() + "::" + spec.name();
            String outcome = neo4j ? "NEO4J_EXACT_IDS" : "CORE_Q_IDS_AND_PARSER";
            return DynamicTest.dynamicTest(key + " [" + outcome + "]", () -> {
                if (neo4j) {
                    org.uet.dse.ocl2cypher.execution.Neo4jTestSupport.assumeEnabled(
                            "OCL2CYPHER_RUN_CARRENTAL_E2E");
                }
                var context = SnapshotObserver.objectsOfClass(fixture.snapshot(), fixture.schema(), spec.context());
                assertFalse(context.isEmpty(), "empty context must not conceal a missing fixture");
                assertTrue(context.containsAll(expected.get(key)), "expected IDs must belong to context");
                var frontend = FrontendCompiler.compile(spec.source(), fixture.schema());
                assertFalse(frontend.isFailure(), () -> "unexpected frontend rejection: " + frontend.primaryDiagnostic());
                // CoreOracle checks lowering/admission; an exception here FAILS this invariant.
                var actual = CoreOracle.violationsOclEq(spec.source(), fixture.schema(), fixture.snapshot());
                assertEquals(actual.size(), new HashSet<>(actual).size(), "duplicate violation IDs");
                assertEquals(expected.get(key), new HashSet<>(actual));
                checkQAndRealization(key, spec.source(), fixture, expected.get(key), neo4j, shared);
            });
        });
    }

    private static void checkQAndRealization(String key, String source,
            CarRentalFixture.Executable fixture, Set<String> expected, boolean neo4j,
            org.uet.dse.ocl2cypher.execution.Neo4jTestSupport.SharedGraph shared) {
        if (neo4j) {
            fixture = fixture.inNamespace(shared.namespace());
        }
        var pipeline = TestPipeline.compile(source, fixture.schema(), fixture.snapshot());
        var graph = pipeline.graph();
        var ids = org.uet.dse.ocl2cypher.qcyp.QInterpreter.violations(
                fixture.schema(), graph, pipeline.core(), pipeline.query());
        assertEquals(ids.size(), new HashSet<>(ids).size(), "Q duplicate violation IDs");
        assertEquals(expected, new HashSet<>(ids), "Q must agree with CSV even if realization rejects");
        var artifact = pipeline.artifact();
        String text = Serializer.cypherText(artifact);
        assertNotNull(text);
        assertFalse(text.isBlank(), "successful realization must serialize");
        if (key.equals("Rental::OfferedGroup") || key.equals("Car::FleetBranchOffersItsGroup")) {
            // Fixed `rel` captures an outer relationship in nested COLLECT navigation.
            assertFalse(java.util.regex.Pattern.compile("\\[\\s*`?rel`?\\s*:").matcher(text).find(),
                    "nested navigation must not reuse the fixed relationship alias rel");
        }
        org.uet.dse.ocl2cypher.cypher.Neo4jCypherParserGate.assertParses(text);
        if (neo4j) {
            assertTrue(graph.modelKey().startsWith("ocl2cypher-e2e-carrental-"));
            System.out.println("CarRental E2E start: " + key);
            var executed = shared.execute(Serializer.serialize(artifact), graph);
            assertTrue(executed.isSuccess(), "Neo4j materialization/query/decode failed for " + key
                    + "; namespace=" + graph.modelKey()
                    + (executed.isFailure() ? "; diagnostic="
                    + redact(executed.primaryDiagnostic().toString(),
                    org.uet.dse.ocl2cypher.execution.Neo4jTestSupport.requiredEnv("NEO4J_PASSWORD")) : ""));
            var actual = executed.value().violationIds();
            assertEquals(actual.size(), new HashSet<>(actual).size(), "Neo4j duplicate IDs");
            assertEquals(expected, new HashSet<>(actual), "Neo4j vs expected CSV: " + key);
            System.out.println("CarRental E2E PASS: " + key);
        }
    }

    private static String redact(String message, String password) {
        String safe = message.replace(password, "[REDACTED]");
        return safe.replaceAll("(?i)((?:neo4j|bolt)(?:\\+s|\\+ssc)?://)[^\\s/@]+@", "$1[REDACTED]@");
    }
}
