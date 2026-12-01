package org.uet.dse.ocl2cypher;

import org.uet.dse.ocl2cypher.execution.Neo4jTestSupport;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.uet.dse.ocl2cypher.execution.UseEvaluationAdapter;
import org.uet.dse.ocl2cypher.input.UseSoilCompiler;
import org.uet.dse.ocl2cypher.input.UseSoilInput;

/**
 * Live closing test for the independent pipeline:
 * USE/SOIL -> canonical graph -> generated Cypher -> Neo4j, compared directly
 * with the official USE evaluator on the same files and snapshot.
 */
class UseSoilNeo4jUseOracleIntegrationTest {

    @TempDir
    Path temporaryDirectory;

    @Test
    void generatedCypherMatchesUseOracleForEveryEmbeddedInvariant() throws Exception {
        Neo4jTestSupport.assumeEnabled("OCL2CYPHER_RUN_NEO4J_E2E");

        String namespace = "ShopE2E" + java.util.UUID.randomUUID()
                .toString().replace("-", "");
        Path fixture = Path.of("..", "example", "shop-use-soil")
                .toAbsolutePath().normalize();
        Path useFile = temporaryDirectory.resolve("shop-e2e.use");
        Path soilFile = temporaryDirectory.resolve("shop-e2e.soil");
        String useSource = Files.readString(fixture.resolve("shop.use"),
                        StandardCharsets.UTF_8)
                .replaceFirst("(?m)^model\\s+Shop\\s*$", "model " + namespace);
        Files.writeString(useFile, useSource, StandardCharsets.UTF_8);
        Files.copy(fixture.resolve("shop.soil"), soilFile);

        UseEvaluationAdapter.Result useOracle =
                UseEvaluationAdapter.evaluate(useFile, soilFile);
        var loaded = UseSoilInput.load(useFile, soilFile);
        assertTrue(loaded.isSuccess(), () -> loaded.diagnostics().toString());
        assertEquals(namespace, loaded.value().schema().modelKey());

        try (var neo4j = new Neo4jTestSupport.SharedGraph(namespace)) {
            for (var invariant : loaded.value().invariants()) {
                var compiled = UseSoilCompiler.compile(useFile, soilFile, invariant.name());
                assertTrue(compiled.isSuccess(), () -> invariant.name() + ": "
                        + compiled.diagnostics());
                assertEquals(namespace, compiled.value().graph().graph().modelKey());
                var executed = neo4j.execute(compiled.value().serializedCypher(),
                        compiled.value().graph().graph());
                assertTrue(executed.isSuccess(), () -> invariant.name() + ": "
                        + executed.diagnostics());
                assertEquals(useOracle.violationsFor(invariant.name()),
                        Set.copyOf(executed.value().violationIds()),
                        "USE oracle differs from generated Cypher for "
                                + invariant.contextClassKey() + "::" + invariant.name());
            }
        }
    }
}
