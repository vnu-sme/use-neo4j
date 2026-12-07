package org.uet.dse.ocl2cypher.caseStudy;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.junit.jupiter.api.parallel.Execution;
import org.junit.jupiter.api.parallel.ExecutionMode;
import org.uet.dse.ocl2cypher.api.CoreOracle;
import org.uet.dse.ocl2cypher.cypher.Neo4jCypherParserGate;
import org.uet.dse.ocl2cypher.cypher.Serializer;
import org.uet.dse.ocl2cypher.execution.Neo4jTestSupport;
import org.uet.dse.ocl2cypher.execution.UseEvaluationAdapter;
import org.uet.dse.ocl2cypher.qcyp.QInterpreter;
import org.uet.dse.ocl2cypher.support.TestPipeline;

/**
 * USE alignment of two rules found while formalizing the tagged encoding under
 * Cypher semantics (Isabelle session UML_OCL_Graph_Verification_Cypher,
 * JavaRules.thy):
 *
 * <ul>
 *   <li>(J1) USE reads an undefined forAll/exists predicate as false
 *       (ExpQuery.evalExistsOrForAll0); the realizer used to return bottom.</li>
 *   <li>(J2) USE evaluates includes/excludes/count on an undefined collection to
 *       false/false/0 (StandardOperationsCollection); the realizer used to
 *       return bottom.</li>
 * </ul>
 *
 * Every invariant is negated or compared so that the old rules give a
 * different violation set. Expected sets are stated here and checked first
 * against the real USE evaluator.
 */
@Execution(ExecutionMode.SAME_THREAD)
class UndefinedPredicateAndSourceAlignmentTest {

    private static final String MODEL = """
            model Alignment

            class Person
            attributes
            age : Integer
            end

            association Reporting between
            Person[0..1] role boss
            Person[*] role reports
            end
            """;

    private static final String SNAPSHOT = """
            !new Person('p_boss')
            !set p_boss.age := 50
            !new Person('p_a')
            !set p_a.age := 20
            !new Person('p_b')
            !new Person('p_free')
            !set p_free.age := 30
            !insert (p_boss, p_a) into Reporting
            !insert (p_boss, p_b) into Reporting
            """;

    /** Invariant name, body, expected violating ids (USE semantics). */
    private static final Map<String, String[]> CASES = new LinkedHashMap<>();
    static {
        // J1: p_b.age is undefined, so p_b's predicate is undefined.
        CASES.put("NotExistsUndefinedPredicate", new String[] {
                "not self.reports->exists(r | r.age > 40)", ""});
        CASES.put("NotForAllUndefinedPredicate", new String[] {
                "not self.reports->forAll(r | r.age > 10)", "p_a|p_b|p_free"});
        // J2: p_boss and p_free have no boss, so self.boss.reports is undefined.
        CASES.put("NotExcludesUndefinedSource", new String[] {
                "not self.boss.reports->excludes(self)", ""});
        CASES.put("NotIncludesUndefinedSource", new String[] {
                "not self.boss.reports->includes(self)", "p_a|p_b"});
        CASES.put("CountUndefinedSource", new String[] {
                "self.boss.reports->count(self) < 2", ""});
    }

    private static final Neo4jTestSupport.SharedGraph GRAPH = new Neo4jTestSupport.SharedGraph(
            "ocl2cypher-e2e-alignment-" + UUID.randomUUID());

    @TempDir
    Path dir;

    @AfterAll
    static void closeGraph() {
        GRAPH.close();
    }

    @Test
    void useCoreQAndCypherAgree() throws Exception {
        run(false);
    }

    @Test
    void neo4jAgreesWithUse() throws Exception {
        Neo4jTestSupport.assumeEnabled("OCL2CYPHER_RUN_ALIGNMENT_E2E");
        run(true);
    }

    private void run(boolean live) throws Exception {
        Path model = Files.writeString(dir.resolve("alignment.use"), MODEL);
        Path soil = Files.writeString(dir.resolve("alignment.soil"), SNAPSHOT);
        StringBuilder ocl = new StringBuilder();
        Map<String, Set<String>> expected = new LinkedHashMap<>();
        for (var c : CASES.entrySet()) {
            ocl.append("context Person inv ").append(c.getKey()).append(":\n  ")
                    .append(c.getValue()[0]).append("\n\n");
            String ids = c.getValue()[1];
            expected.put("Person::" + c.getKey(),
                    ids.isEmpty() ? Set.of() : Set.of(ids.split("\\|")));
        }
        Path invariants = Files.writeString(dir.resolve("alignment.ocl"), ocl.toString());

        var use = UseEvaluationAdapter.evaluate(model, invariants, soil);
        assertEquals(expected, use.violations(), "V_USE vs stated expectations");

        CarRentalFixture.Executable fixture = CarRentalFixture.read(model, soil).toExecutable();
        var schema = live ? fixture.inNamespace(GRAPH.namespace()).schema() : fixture.schema();
        var snapshot = fixture.snapshot();
        for (var spec : CaseStudyReplayer.loadInvariants(invariants)) {
            String key = spec.context() + "::" + spec.name();
            assertEquals(expected.get(key), new HashSet<>(CoreOracle.violationsOclEq(
                    spec.source(), schema, snapshot)), "Core oracle: " + key);

            var pipeline = TestPipeline.compile(spec.source(), schema, snapshot);
            assertEquals(expected.get(key), new HashSet<>(QInterpreter.violations(schema,
                    pipeline.graph(), pipeline.core(), pipeline.query())), "Q oracle: " + key);

            var artifact = pipeline.artifact();
            Neo4jCypherParserGate.assertParses(Serializer.cypherText(artifact));
            if (live) {
                var executed = GRAPH.execute(Serializer.serialize(artifact), pipeline.graph());
                assertTrue(executed.isSuccess(), () -> "Neo4j execution failed for " + key
                        + ": " + executed.diagnostics());
                assertEquals(expected.get(key), new HashSet<>(executed.value().violationIds()),
                        "Neo4j vs USE: " + key);
            }
        }
    }
}
