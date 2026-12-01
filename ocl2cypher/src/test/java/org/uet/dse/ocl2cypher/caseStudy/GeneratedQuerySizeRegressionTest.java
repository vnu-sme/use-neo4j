package org.uet.dse.ocl2cypher.caseStudy;

import java.nio.file.Path;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.uet.dse.ocl2cypher.api.FrontendCompiler;
import org.uet.dse.ocl2cypher.cypher.CypherAst;
import org.uet.dse.ocl2cypher.cypher.Neo4jCypherParserGate;
import org.uet.dse.ocl2cypher.cypher.Realization;
import org.uet.dse.ocl2cypher.cypher.Serializer;
import org.uet.dse.ocl2cypher.graph.GraphBuilder;
import org.uet.dse.ocl2cypher.graph.GraphModel;
import org.uet.dse.ocl2cypher.support.TestPipeline;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Guards the scope-aware realization against reintroducing textual tree explosion. */
class GeneratedQuerySizeRegressionTest {
    private static final Path BASE = Path.of("..", "example", "carrental", "umlmm");

    @Test
    void repeatedTaggedObservationsEvaluateEachSourceOccurrenceOnce() throws Exception {
        var fixture = CarRentalFixture.read(BASE.resolve("carrentalmodel.use"),
                BASE.resolve("carrental-experiment.soil")).toExecutable();

        Map<String, Counts> expected = Map.of(
                "Car::GloballyUniqueId", new Counts(3, 2),
                "CarGroup::QualityNotReflexive", new Counts(2, 0),
                "Branch::ManagerSalaryDominates", new Counts(4, 2));
        for (var spec : CaseStudyReplayer.loadInvariants(BASE.resolve("invariants-extended.ocl"))) {
            String key = spec.context() + "::" + spec.name();
            if (!expected.containsKey(key)) continue;
            var artifact = TestPipeline.compile(spec.source(), fixture.schema(),
                    fixture.snapshot()).artifact();
            String text = Serializer.cypherText(artifact);
            Counts counts = expected.get(key);
            assertEquals(counts.collectSubqueries(), occurrences(text, "COLLECT {"), key);
            assertEquals(counts.attributeSlotPaths(),
                    occurrences(text, GraphModel.OBJECT_HAS_ATTRIBUTE), key);
            assertTrue(text.length() < 20_000,
                    () -> key + " unexpectedly expanded to " + text.length() + " characters");
            if (key.equals("Branch::ManagerSalaryDominates")) {
                assertTrue(text.length() < 7_000,
                        () -> key + " did not benefit from Q common-subexpression elimination: "
                                + text.length() + " characters");
            }
            Neo4jCypherParserGate.assertParses(text);
        }
    }

    @Test
    void longE2eNamespaceIsParameterDataRatherThanRepeatedQueryText() throws Exception {
        var fixture = CarRentalFixture.read(BASE.resolve("carrentalmodel.use"),
                BASE.resolve("carrental-experiment.soil")).toExecutable();
        var spec = CaseStudyReplayer.loadInvariants(BASE.resolve("invariants-extended.ocl"))
                .stream().filter(s -> s.name().equals("GloballyUniqueId")).findFirst().orElseThrow();
        var pipeline = TestPipeline.compile(spec.source(), fixture.schema(), fixture.snapshot());

        String longKey = "ocl2cypher-e2e-carrental-00000000-0000-0000-0000-000000000000";
        var scoped = fixture.inNamespace(longKey);
        GraphModel longGraph = GraphBuilder.build(scoped.schema(), scoped.snapshot()).value().graph();

        var shortArtifact = pipeline.artifact();
        var longRealized = Realization.realize(pipeline.query(), longGraph,
                CypherAst.Dialect.CYPHER_5);
        assertTrue(longRealized.isSuccess(), () -> longRealized.diagnostics().toString());
        var longArtifact = longRealized.value();
        String shortText = Serializer.cypherText(shortArtifact);
        String longText = Serializer.cypherText(longArtifact);
        assertEquals(shortText, longText, "model namespace must not be duplicated as text");
        assertTrue(longText.contains("$__oclModelKey"));
        assertFalse(longText.contains(longKey));
        assertTrue(longArtifact.parameters().stream().anyMatch(p ->
                p.logicalTypeTag().equals("Physical:ModelKey")
                        && longKey.equals(p.canonicalValue())));
        Neo4jCypherParserGate.assertParses(longText);
    }

    @Test
    void everyAdmittedCarRentalInvariantProducesBoundParseableCypher() throws Exception {
        var fixture = CarRentalFixture.read(BASE.resolve("carrentalmodel.use"),
                BASE.resolve("carrental-experiment.soil")).toExecutable();
        int generated = 0;
        for (var spec : CaseStudyReplayer.loadInvariants(BASE.resolve("invariants-extended.ocl"))) {
            var frontend = FrontendCompiler.compile(spec.source(), fixture.schema());
            if (frontend.isFailure()) continue;
            String key = spec.context() + "::" + spec.name();
            var pipeline = TestPipeline.compile(spec.source(), fixture.schema(),
                    fixture.snapshot());
            var artifact = pipeline.artifact();
            String text = Serializer.cypherText(artifact);
            assertTrue(text.length() < 20_000,
                    () -> key + " unexpectedly expanded to " + text.length() + " characters");
            assertEquals(1, artifact.parameters().stream()
                    .filter(p -> p.logicalTypeTag().equals("Physical:ModelKey")).count(), key);
            assertFalse(text.contains(pipeline.graph().modelKey()),
                    key + " must reference the model-key parameter, not copy its payload");
            Neo4jCypherParserGate.assertParses(text);
            generated++;
        }
        assertEquals(25, generated, "CarRental admitted-query inventory changed");
    }

    private static int occurrences(String text, String needle) {
        int count = 0;
        for (int at = 0; (at = text.indexOf(needle, at)) >= 0; at += needle.length()) count++;
        return count;
    }

    private record Counts(int collectSubqueries, int attributeSlotPaths) {}
}
