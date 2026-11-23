package org.uet.dse.ocl2cypher.trace;

import org.uet.dse.ocl2cypher.api.*;
import org.uet.dse.ocl2cypher.core.*;
import org.uet.dse.ocl2cypher.cypher.*;
import org.uet.dse.ocl2cypher.cypher.CypherAst.GeneratedArtifact;
import org.uet.dse.ocl2cypher.cypher.Serializer.Serialized;
import org.uet.dse.ocl2cypher.diagnostics.Result;
import org.uet.dse.ocl2cypher.graph.GraphModel;
import org.uet.dse.ocl2cypher.qcyp.*;
import org.uet.dse.ocl2cypher.source.model.SchemaModel;
import org.uet.dse.ocl2cypher.source.omg.OmgAs;

/** Optional observer; core compilation never depends on trace collection. */
public final class TracingCompiler {
    private TracingCompiler() { }

    public static Result<java.util.List<OmgAs.OmgDocument>> compile(
            String source, SchemaModel sm, TraceCollector traces) {
        Result<java.util.List<OmgAs.OmgDocument>> result = FrontendCompiler.compile(source, sm);
        if (result.isSuccess()) {
            for (OmgAs.OmgDocument document : result.value()) {
                String documentId = "omg-document:" + document.contextClassKey;
                traces.record(Trace.Stage.E_SM, document.span, documentId, "E-DOC");
                for (OmgAs.Constraint constraint : document.constraints) {
                    String name = constraint.name == null ? "<anonymous>" : constraint.name;
                    traces.record(Trace.Stage.E_SM, constraint.specification.span,
                            documentId + ":constraint:" + name, "E-CONTEXT");
                }
            }
        }
        return result;
    }

    public static Result<CoreInvariant> lower(SchemaModel sm,
                                              OmgAs.OmgDocument document,
                                              OmgAs.Constraint invariant,
                                              TraceCollector traces) {
        Result<CoreInvariant> result = CoreLowering.lower(sm, document, invariant);
        if (result.isSuccess()) {
            String name = invariant.name == null ? "<anonymous>" : invariant.name;
            traces.record(Trace.Stage.N_SM,
                    "omg-document:" + document.contextClassKey + ":constraint:" + name,
                    "core-invariant:" + document.contextClassKey + "::" + name,
                    "N-INVARIANT");
        }
        return result;
    }

    public static Result<QQuery> translate(CoreInvariant invariant, TraceCollector traces) {
        Result<QQuery> result = QCypTranslator.translate(invariant);
        if (result.isSuccess()) {
            String name = invariant.invariantName() == null
                    ? "<anonymous>" : invariant.invariantName();
            traces.record(Trace.Stage.T_G,
                    "core-invariant:" + invariant.contextClassKey() + "::" + name,
                    "q-violations:" + invariant.contextClassKey() + "::" + name,
                    "T-Q-VIOLATIONS");
        }
        return result;
    }

    public static Result<GeneratedArtifact> realize(QQuery query, GraphModel graph,
                                                    CypherAst.Dialect dialect,
                                                    TraceCollector traces) {
        Result<GeneratedArtifact> result = Realization.realize(query, graph, dialect);
        if (result.isSuccess()) {
            String sourceId = traces.traces().stream()
                    .filter(trace -> trace.stage() == Trace.Stage.T_G)
                    .reduce((a, b) -> b).map(Trace::targetId)
                    .orElse("q-violations:" + query.contextClassKey() + "::<anonymous>");
            traces.record(Trace.Stage.R, sourceId, "cypher-artifact:violations",
                    "R-Q-VIOLATIONS");
        }
        return result;
    }

    public static Serialized serialize(GeneratedArtifact artifact, TraceCollector traces) {
        Serialized serialized = Serializer.serialize(artifact);
        traces.record(Trace.Stage.S,
                "cypher-artifact:violations",
                "serialized-cypher",
                "S-ARTIFACT");
        return serialized;
    }
}
