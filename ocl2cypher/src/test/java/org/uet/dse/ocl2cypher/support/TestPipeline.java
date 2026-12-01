package org.uet.dse.ocl2cypher.support;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import org.uet.dse.ocl2cypher.api.FrontendCompiler;
import org.uet.dse.ocl2cypher.core.CoreInvariant;
import org.uet.dse.ocl2cypher.core.CoreLowering;
import org.uet.dse.ocl2cypher.cypher.CypherAst;
import org.uet.dse.ocl2cypher.cypher.Realization;
import org.uet.dse.ocl2cypher.cypher.Serializer;
import org.uet.dse.ocl2cypher.graph.GraphBuilder;
import org.uet.dse.ocl2cypher.graph.GraphModel;
import org.uet.dse.ocl2cypher.qcyp.QCypTranslator;
import org.uet.dse.ocl2cypher.qcyp.QQuery;
import org.uet.dse.ocl2cypher.qcyp.QValidator;
import org.uet.dse.ocl2cypher.source.model.SchemaModel;
import org.uet.dse.ocl2cypher.source.model.Snapshot;

/**
 * One invariant taken through frontend, lowering, graph construction and
 * translation, asserting that every stage succeeds and that the Q query is
 * well formed. {@link #artifact()} and {@link #cypher()} add realization.
 */
public record TestPipeline(SchemaModel schema, Snapshot snapshot, CoreInvariant core,
                           GraphModel graph, QQuery query) {

    public static TestPipeline compile(String ocl, SchemaModel schema, Snapshot snapshot) {
        var frontend = FrontendCompiler.compile(ocl, schema);
        assertTrue(frontend.isSuccess(), () -> "frontend: " + frontend.diagnostics());
        var document = frontend.value().get(0);
        assertEquals(1, document.constraints.size(), "one invariant per compiled source");
        var core = CoreLowering.lower(schema, document, document.constraints.get(0));
        assertTrue(core.isSuccess(), () -> "lowering: " + core.diagnostics());
        var graph = GraphBuilder.build(schema, snapshot);
        assertTrue(graph.isSuccess(), () -> "graph: " + graph.diagnostics());
        var query = QCypTranslator.translate(core.value());
        assertTrue(query.isSuccess(), () -> "translation: " + query.diagnostics());
        var errors = QValidator.validate(query.value());
        assertTrue(errors.isEmpty(), () -> "Q well-formedness: " + errors);
        return new TestPipeline(schema, snapshot, core.value(), graph.value().graph(),
                query.value());
    }

    /** The realized Cypher artifact for this query and graph. */
    public CypherAst.GeneratedArtifact artifact() {
        var realized = Realization.realize(query, graph, CypherAst.Dialect.CYPHER_5);
        assertTrue(realized.isSuccess(), () -> "realization: " + realized.diagnostics());
        return realized.value();
    }

    public String cypher() {
        return Serializer.cypherText(artifact());
    }
}
