package org.uet.dse.ocl2cypher.caseStudy;

import java.util.stream.Stream;
import org.junit.jupiter.api.DynamicTest;
import org.junit.jupiter.api.TestFactory;
import org.uet.dse.ocl2cypher.execution.Neo4jTestSupport;

/** Opt-in only. One committed graph per suite; one read transaction per admitted invariant. */
@org.junit.jupiter.api.parallel.Execution(org.junit.jupiter.api.parallel.ExecutionMode.SAME_THREAD)
class CarRentalNeo4jReplayTest {
    private static final Neo4jTestSupport.SharedGraph GRAPH = new Neo4jTestSupport.SharedGraph(
            "ocl2cypher-e2e-carrental-" + java.util.UUID.randomUUID());
    @org.junit.jupiter.api.AfterAll static void closeGraph() { GRAPH.close(); }
    @TestFactory Stream<DynamicTest> successfulRealizationsMatchNeo4j() throws Exception {
        return CarRentalInvariantReplayTest.cases(true, GRAPH);
    }
}
