package org.uet.dse.ocl2cypher.execution;

import java.util.Map;
import org.junit.jupiter.api.Assumptions;
import org.neo4j.driver.AuthTokens;
import org.neo4j.driver.Driver;
import org.neo4j.driver.GraphDatabase;
import org.neo4j.driver.Session;
import org.neo4j.driver.SessionConfig;
import org.uet.dse.ocl2cypher.cypher.Serializer;
import org.uet.dse.ocl2cypher.diagnostics.Result;
import org.uet.dse.ocl2cypher.diagnostics.Stage;
import org.uet.dse.ocl2cypher.graph.GraphModel;

/**
 * Shared setup for the opt-in Neo4j tests.
 *
 * <p>Connection settings come from {@code NEO4J_URI}, {@code NEO4J_DB},
 * {@code NEO4J_USER} and {@code NEO4J_PASSWORD}. Every test graph lives in its
 * own model namespace, which is deleted when the test is done unless
 * {@code OCL2CYPHER_KEEP_E2E_GRAPHS=true} keeps it for inspection.
 */
public final class Neo4jTestSupport {
    private Neo4jTestSupport() {
    }

    public static String env(String name, String fallback) {
        String value = System.getenv(name);
        return value == null || value.isBlank() ? fallback : value;
    }

    /** A required, non-blank environment variable; the test fails when it is missing. */
    public static String requiredEnv(String name) {
        String value = env(name, null);
        if (value == null) {
            throw new AssertionError("Neo4j test requires environment variable " + name);
        }
        return value;
    }

    /** Skip the calling test unless {@code flag=true}: live tests write to the database. */
    public static void assumeEnabled(String flag) {
        Assumptions.assumeTrue("true".equalsIgnoreCase(env(flag, "false")),
                "Set " + flag + "=true to enable database writes in a disposable test database");
    }

    /** Materialize {@code graph}, run one query on it, then clean up its namespace. */
    public static Result<Neo4jExecutionAdapter.ExecutionResult> runOnce(
            Serializer.Serialized serialized, GraphModel graph) {
        try (SharedGraph shared = new SharedGraph(graph.modelKey())) {
            return shared.execute(serialized, graph);
        }
    }

    /**
     * One graph namespace, materialized on first use and shared by several
     * queries. {@link #close()} deletes the namespace and the connection.
     */
    public static final class SharedGraph implements AutoCloseable {
        private final String namespace;
        private Driver driver;
        private Session session;
        private boolean attempted;
        private RuntimeException setupFailure;

        public SharedGraph(String namespace) {
            this.namespace = namespace;
        }

        public String namespace() {
            return namespace;
        }

        public synchronized Result<Neo4jExecutionAdapter.ExecutionResult> execute(
                Serializer.Serialized serialized, GraphModel graph) {
            if (!namespace.equals(graph.modelKey())) {
                throw new IllegalArgumentException("graph " + graph.modelKey()
                        + " is outside the shared namespace " + namespace);
            }
            if (!attempted) {
                attempted = true;
                try {
                    driver = GraphDatabase.driver(requiredEnv("NEO4J_URI"), AuthTokens.basic(
                            requiredEnv("NEO4J_USER"), requiredEnv("NEO4J_PASSWORD")));
                    driver.verifyConnectivity();
                    session = driver.session(SessionConfig.forDatabase(requiredEnv("NEO4J_DB")));
                    Neo4jExecutionAdapter.materializeGraph(session, graph);
                    System.out.println("Neo4j test graph loaded; namespace=" + namespace);
                } catch (RuntimeException failure) {
                    setupFailure = failure;
                }
            }
            if (setupFailure != null) {
                return Result.failure(Stage.EXECUTION, "EXECUTION_FAILED",
                        "Neo4j test graph setup failed: " + setupFailure.getMessage());
            }
            return Neo4jExecutionAdapter.execute(session, serialized, Map.of(), graph);
        }

        @Override
        public synchronized void close() {
            try {
                if (session != null) {
                    if (!"true".equalsIgnoreCase(env("OCL2CYPHER_KEEP_E2E_GRAPHS", "false"))) {
                        session.run("MATCH (n {modelKey: $modelKey}) DETACH DELETE n",
                                Map.of("modelKey", namespace)).consume();
                    }
                    session.close();
                }
            } finally {
                if (driver != null) driver.close();
            }
        }
    }
}
