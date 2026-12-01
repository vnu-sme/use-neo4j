package org.uet.dse.ocl2cypher.graph;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.uet.dse.ocl2cypher.runtime.OclType;
import org.uet.dse.ocl2cypher.runtime.OclValue;
import org.uet.dse.ocl2cypher.source.model.SchemaModel;
import org.uet.dse.ocl2cypher.source.model.Snapshot;
import org.uet.dse.ocl2cypher.source.model.UmlAssociation;
import org.uet.dse.ocl2cypher.source.model.UmlAttribute;
import org.uet.dse.ocl2cypher.source.model.UmlClass;

class Uml2GraphEncodingContractTest {

    @Test
    void canonicalBuilderProducesAClosedV75ContractArtifact() {
        SchemaModel schema = schema("contract");
        Snapshot snapshot = Snapshot.builder()
                .object("alice", "Person")
                .attribute("alice", "name", new OclValue.StringValue("Alice"))
                .object("team", "Team")
                .link("Membership", "team", "alice")
                .build();

        var built = GraphBuilder.build(schema, snapshot);
        assertTrue(built.isSuccess(), () -> built.diagnostics().toString());
        var checked = GraphEncodingValidator.validate(built.value().graph());

        assertTrue(checked.isSuccess(), () -> checked.diagnostics().toString());
        assertEquals(Uml2GraphEncodingContract.PROFILE, GraphModel.ENCODING_PROFILE);
        assertEquals(Uml2GraphEncodingContract.VERSION, GraphModel.ENCODING_VERSION);
        assertEquals(2, checked.value().objectCount());
        assertEquals(1, checked.value().slotCount());
        assertTrue(ValidRepChecker.check(schema, snapshot, built.value().graph()).isSuccess());
        assertEquals("Person", GraphObservation.directType(built.value().graph(), "alice"));
        var mapping = MetamodelMapping.canonical();
        assertEquals("InstanceOf", mapping.relationship(
                MetamodelMapping.RelationshipKind.OBJECT_TYPING).physicalType());
        assertEquals("InstanceOf", mapping.relationship(
                MetamodelMapping.RelationshipKind.SLOT_TYPING).physicalType());
        assertEquals(2, built.value().graph().relationships().stream()
                .filter(edge -> GraphModel.INSTANCE_OF.equals(edge.physicalType()))
                .filter(edge -> built.value().graph().node(edge.sourceKey()).labels()
                        .contains(Uml2GraphEncodingContract.Label.OBJECT))
                .count(), "one direct typing edge per object");
        assertEquals(1, built.value().graph().relationships().stream()
                .filter(edge -> GraphModel.INSTANCE_OF.equals(edge.physicalType()))
                .filter(edge -> built.value().graph().node(edge.sourceKey()).labels()
                        .contains(Uml2GraphEncodingContract.Label.ATTRIBUTE_VALUE))
                .count(), "one typing edge per stored slot");
    }

    @Test
    void sharedTypingTypeRejectsCrossedEndpointLabelsAndWrongKeyKinds() {
        GraphModel original = GraphBuilder.build(schema("typing"), Snapshot.builder()
                .object("alice", "Person")
                .attribute("alice", "name", new OclValue.StringValue("Alice"))
                .build()).value().graph();
        var edges = original.relationships().stream()
                .filter(edge -> GraphModel.INSTANCE_OF.equals(edge.physicalType())).toList();
        assertEquals(2, edges.size());
        for (var edge : edges) {
            var other = edges.stream().filter(candidate -> candidate != edge).findFirst().orElseThrow();
            for (boolean crossEndpoints : List.of(true, false)) {
                GraphModel corrupted = copy(original);
                corrupted.relationships().remove(edge);
                String key = edge.stableKey();
                // Use the other role's well-formed key, while keeping this edge's endpoints.
                if (!crossEndpoints) {
                    key = GraphKeyDecoder.decode(other.stableKey()).kind() == GraphKey.Kind.OBJECT_TYPING
                            ? GraphKey.of("typing", GraphKey.Kind.OBJECT_TYPING, "wrong")
                            : GraphKey.of("typing", GraphKey.Kind.SLOT_TYPING, "wrong", "key");
                }
                corrupted.addRelationship(new GraphModel.Relationship(key,
                        edge.modelKey(), edge.projection(), edge.physicalType(), edge.sourceKey(),
                        crossEndpoints ? other.targetKey() : edge.targetKey(), edge.properties()));
                var checked = GraphEncodingValidator.validate(corrupted);
                assertTrue(checked.isFailure(), "different typing roles must not be interchangeable");
                assertEquals(crossEndpoints
                                ? (original.node(edge.sourceKey()).labels().contains("Object")
                                        ? "G_OBJECT_TYPING" : "G_SLOT_CONTRACT")
                                : "G_RELATIONSHIP_CONTRACT",
                        checked.primaryDiagnostic().code());
            }
        }
    }

    @Test
    void rejectsPreviousEncodingVersion() {
        GraphModel original = GraphBuilder.build(schema("old"), Snapshot.builder().build())
                .value().graph();
        GraphModel old = new GraphModel("old");
        for (var node : original.nodes()) {
            var properties = new java.util.LinkedHashMap<>(node.properties());
            if (node.labels().contains("Model")) properties.put("encodingVersion", "7.4");
            old.addNode(new GraphModel.Node(node.stableKey(), node.modelKey(), node.projection(),
                    node.observationRole(), node.labels(), properties));
        }
        original.relationships().forEach(old::addRelationship);
        var checked = GraphEncodingValidator.validate(old);
        assertTrue(checked.isFailure());
        assertEquals("G_PROFILE_VERSION", checked.primaryDiagnostic().code());
    }

    @Test
    void contractRejectsASecondDirectTypingEdgeEvenWhenTheKeyIsWellFormed() {
        SchemaModel schema = SchemaModel.builder("typing")
                .clazz(UmlClass.of("Person"))
                .build();
        GraphModel original = GraphBuilder.build(schema,
                Snapshot.builder().object("alice", "Person").build()).value().graph();
        GraphModel corrupted = copy(original);
        corrupted.addRelationship(new GraphModel.Relationship(
                GraphKey.of("typing", GraphKey.Kind.OBJECT_TYPING, "ghost"),
                "typing", GraphModel.Projection.TYPING,
                GraphModel.INSTANCE_OF,
                GraphKey.object("typing", "alice"),
                GraphKey.clazz("typing", "Person"),
                Map.of(Uml2GraphEncodingContract.Property.MODEL_KEY, "typing")));

        var checked = GraphEncodingValidator.validate(corrupted);
        assertTrue(checked.isFailure());
        assertEquals("G_OBJECT_TYPING", checked.primaryDiagnostic().code());
    }

    @Test
    void stableKeysCannotEscapeTheDeclaredModelScope() {
        GraphModel graph = new GraphModel("expected");
        graph.addNode(new GraphModel.Node(GraphKey.model("foreign"), "expected",
                GraphModel.Projection.REPOSITORY_CONTROL, "MODEL_ROOT",
                List.of(Uml2GraphEncodingContract.Label.MODEL), Map.of(
                        Uml2GraphEncodingContract.Property.MODEL_KEY, "expected",
                        Uml2GraphEncodingContract.Property.ENCODING_PROFILE,
                        Uml2GraphEncodingContract.PROFILE,
                        Uml2GraphEncodingContract.Property.ENCODING_VERSION,
                        Uml2GraphEncodingContract.VERSION)));

        var checked = GraphEncodingValidator.validate(graph);
        assertTrue(checked.isFailure());
        assertEquals("G_KEY_CONTRACT", checked.primaryDiagnostic().code());
    }

    @Test
    void associationAndCodecPropertyNamesComeFromOneContract() {
        SchemaModel schema = schema("metadata");
        GraphModel graph = GraphBuilder.build(schema, Snapshot.builder()
                .object("alice", "Person")
                .attribute("alice", "name", new OclValue.StringValue("Alice"))
                .object("team", "Team")
                .link("Membership", "team", "alice")
                .build()).value().graph();

        GraphModel.Relationship declaration = graph.relationships().stream()
                .filter(edge -> GraphModel.ASSOCIATE_WITH.equals(edge.physicalType()))
                .findFirst().orElseThrow();
        assertEquals("Membership", declaration.properties().get(
                Uml2GraphEncodingContract.Property.ASSOCIATION_KEY));
        assertEquals("members", declaration.properties().get(
                Uml2GraphEncodingContract.Property.TARGET_ROLE));

        GraphModel.Node slot = graph.nodes().stream()
                .filter(node -> "ATTRIBUTE_VALUE".equals(node.observationRole()))
                .findFirst().orElseThrow();
        assertEquals(Uml2GraphEncodingContract.Codec.DEFINED,
                slot.properties().get(Uml2GraphEncodingContract.Codec.VALUE_STATE));
        assertEquals(Uml2GraphEncodingContract.Codec.STRING,
                slot.properties().get(Uml2GraphEncodingContract.Codec.CODEC_ID));
    }

    private static SchemaModel schema(String modelKey) {
        return SchemaModel.builder(modelKey)
                .clazz(UmlClass.of("Team"))
                .clazz(UmlClass.of("Person"))
                .attribute(UmlAttribute.of("Person", "name", OclType.STRING))
                .association(UmlAssociation.binary("Membership", "Team",
                        "team", "Person", "members"))
                .build();
    }

    private static GraphModel copy(GraphModel original) {
        GraphModel copy = new GraphModel(original.modelKey());
        original.nodes().forEach(copy::addNode);
        original.relationships().forEach(copy::addRelationship);
        return copy;
    }
}
