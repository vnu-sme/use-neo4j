package org.uet.dse.ocl2cypher.input;

import java.nio.file.Path;
import java.util.List;
import java.util.Objects;
import org.uet.dse.ocl2cypher.graph.GraphBuilder;
import org.uet.dse.ocl2cypher.source.model.SchemaModel;
import org.uet.dse.ocl2cypher.source.model.Snapshot;

/** Canonical input and, when loaded from USE, its already checked graph. */
public record ModelInputBundle(Path schemaPath,
                               Path snapshotPath,
                               SchemaModel schema,
                               Snapshot snapshot,
                               List<SourceInvariant> invariants,
                               GraphBuilder.GraphBuildArtifact preparedGraph) {
    public ModelInputBundle(Path schemaPath, Path snapshotPath, SchemaModel schema,
                            Snapshot snapshot, List<SourceInvariant> invariants) {
        this(schemaPath, snapshotPath, schema, snapshot, invariants, null);
    }

    public ModelInputBundle {
        schemaPath = Objects.requireNonNull(schemaPath, "schema path")
                .toAbsolutePath().normalize();
        snapshotPath = Objects.requireNonNull(snapshotPath, "snapshot path")
                .toAbsolutePath().normalize();
        Objects.requireNonNull(schema, "schema");
        Objects.requireNonNull(snapshot, "snapshot");
        invariants = List.copyOf(Objects.requireNonNull(invariants, "invariants"));
    }
}
