package org.uet.dse.ocl2cypher.caseStudy;

import java.util.UUID;
import java.util.stream.Stream;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.DynamicTest;
import org.junit.jupiter.api.TestFactory;
import org.junit.jupiter.api.parallel.Execution;
import org.junit.jupiter.api.parallel.ExecutionMode;
import org.uet.dse.ocl2cypher.execution.Neo4jTestSupport;

/** Opt-in Medical execution: one graph materialization for all 36 invariants. */
@Execution(ExecutionMode.SAME_THREAD)
class MedicalNeo4jReplayTest {
    private static final Neo4jTestSupport.SharedGraph GRAPH = new Neo4jTestSupport.SharedGraph(
            "ocl2cypher-e2e-medical-" + UUID.randomUUID());

    @AfterAll
    static void closeGraph() {
        GRAPH.close();
    }

    @TestFactory
    Stream<DynamicTest> medicalRealizationsMatchNeo4j() throws Exception {
        return MedicalInvariantReplayTest.cases(true, GRAPH);
    }
}
