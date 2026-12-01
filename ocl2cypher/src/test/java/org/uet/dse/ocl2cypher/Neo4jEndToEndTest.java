package org.uet.dse.ocl2cypher;

import org.uet.dse.ocl2cypher.support.TestPipeline;

import org.uet.dse.ocl2cypher.cypher.Serializer;

import java.util.List;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.uet.dse.ocl2cypher.api.CoreOracle;
import org.uet.dse.ocl2cypher.execution.Neo4jTestSupport;
import org.uet.dse.ocl2cypher.graph.GraphModel;
import org.uet.dse.ocl2cypher.runtime.OclType;
import org.uet.dse.ocl2cypher.runtime.OclValue;
import org.uet.dse.ocl2cypher.source.model.SchemaModel;
import org.uet.dse.ocl2cypher.source.model.Snapshot;
import org.uet.dse.ocl2cypher.source.model.UmlAttribute;
import org.uet.dse.ocl2cypher.source.model.UmlClass;

import static org.junit.jupiter.api.Assertions.*;

/**
 * End-to-end oracle: {@code Core violations == Neo4j-executed violations}.
 *
 * <p>This is the closing edge of the differential — {@code Core} evaluates over
 * {@code SM,SN}; {@code R}/{@code S} lower to Cypher; the adapter materializes
 * the SAME {@code G} into Neo4j and runs the query. Agreement here transitively
 * validates the whole chain against a real engine, so a bottom carried only as a
 * tag (missing attribute) has to reach the same violation set on the database as
 * in the source oracle.
 *
 * <p>Database writes require {@code OCL2CYPHER_RUN_NEO4J_E2E=true} and explicit
 * {@code NEO4J_URI/USER/PASSWORD/DB}. Once opted in, connection/authentication
 * failures fail the test instead of skipping it. Use a disposable test database.
 * Each run owns a random model namespace; materialization never targets "m".
 * The namespace is deleted afterwards unless OCL2CYPHER_KEEP_E2E_GRAPHS=true.
 */
class Neo4jEndToEndTest {

    private static String freshModelKey() {
        return "ocl2cypher-e2e-" + java.util.UUID.randomUUID();
    }

    private record Compiled(Serializer.Serialized serialized, GraphModel graph) {}

    private Compiled buildRequest(String ocl, SchemaModel sm, Snapshot sn) {
        var pipeline = TestPipeline.compile(ocl, sm, sn);
        return new Compiled(Serializer.serialize(pipeline.artifact()), pipeline.graph());
    }

    private List<String> executeIntegration(Compiled compiled) {
        assertTrue(compiled.graph().modelKey().startsWith("ocl2cypher-e2e-"),
                "refuse materialization outside E2E namespace");
        var result = Neo4jTestSupport.runOnce(compiled.serialized(), compiled.graph());
        assertTrue(result.isSuccess(),
                () -> "Neo4j is enabled but connection/materialization/query/decode failed: "
                        + result.primaryDiagnostic());
        return result.value().violationIds();
    }

    @Test
    void nameInvariantViolationsMatchNeo4j() {
        Neo4jTestSupport.assumeEnabled("OCL2CYPHER_RUN_NEO4J_E2E");
        SchemaModel sm = SchemaModel.builder(freshModelKey())
                .clazz(UmlClass.of("Person"))
                .attribute(UmlAttribute.of("Person", "name", OclType.STRING))
                .build();
        Snapshot sn = Snapshot.builder()
                .object("alice", "Person")
                .attribute("alice", "name", new OclValue.StringValue("Alice"))
                .object("bob", "Person")
                .attribute("bob", "name", new OclValue.StringValue("Bob"))
                .object("carol", "Person") // missing name → bottom → violation
                .build();
        String ocl = "context Person inv NamedAlice: self.name = 'Alice'";

        List<String> core = CoreOracle.violationsOclEq(ocl, sm, sn);
        List<String> neo = executeIntegration(buildRequest(ocl, sm, sn));

        assertEquals(Set.copyOf(core), Set.copyOf(neo),
                "Neo4j violation set must equal the Core oracle, bottom included");
        assertEquals(Set.of("bob", "carol"), Set.copyOf(neo));
    }

    @Test
    void fixtureNamespacesAreUniqueAndNotTheApplicationModel() {
        String first = freshModelKey();
        String second = freshModelKey();
        assertNotEquals(first, second);
        assertNotEquals("m", first);
        assertTrue(first.startsWith("ocl2cypher-e2e-"));
        assertDoesNotThrow(() -> java.util.UUID.fromString(first.substring("ocl2cypher-e2e-".length())));
    }
}
