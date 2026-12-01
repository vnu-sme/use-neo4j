package org.uet.dse.ocl2cypher.graph;

import java.util.Collections;
import java.util.EnumMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import org.uet.dse.ocl2cypher.runtime.OclType;
import org.uet.dse.ocl2cypher.source.model.UmlAssociation.AssociationKind;

/**
 * The closed M2 witness {@code rules(T_MM)} for the supported UMLMM profile.
 *
 * <p>This object contains vocabulary only.  It has no M1 declaration keys and
 * creates no graph elements.  {@link MetamodelTranslator} instantiates these
 * templates for one {@code SchemaModel}; {@link GraphBuilder} then consumes
 * that catalogue instead of embedding physical PGMM names in its rules.
 */
public final class MetamodelMapping {

    public enum NodeKind {
        MODEL,
        CLASS,
        ATTRIBUTE,
        OBJECT,
        ASSOCIATION_CLASS_OBJECT,
        ATTRIBUTE_VALUE
    }

    public enum RelationshipKind {
        GENERALIZATION,
        CLASS_ATTRIBUTE,
        BINARY_ASSOCIATION,
        ASSOCIATION_CLASS_SCHEMA_SOURCE,
        ASSOCIATION_CLASS_SCHEMA_TARGET,
        ASSOCIATION_CLASS_SOURCE_PARTICIPANT,
        ASSOCIATION_CLASS_TARGET_PARTICIPANT,
        OBJECT_TYPING,
        OBJECT_ATTRIBUTE,
        SLOT_TYPING,
        BINARY_LINK
    }

    public record NodeBinding(GraphModel.Projection projection,
                              String observationRole,
                              List<String> labels) {
        public NodeBinding {
            Objects.requireNonNull(projection);
            Objects.requireNonNull(observationRole);
            labels = List.copyOf(labels);
            if (labels.isEmpty()) {
                throw new IllegalArgumentException("node binding requires a label");
            }
        }
    }

    public record RelationshipBinding(GraphModel.Projection projection, String physicalType) {
        public RelationshipBinding {
            Objects.requireNonNull(projection);
            Objects.requireNonNull(physicalType);
        }
    }

    public record PropertyBinding(String physicalName, String codecId) {
        public PropertyBinding {
            Objects.requireNonNull(physicalName);
            Objects.requireNonNull(codecId);
        }
    }

    private final Map<NodeKind, NodeBinding> nodes;
    private final Map<RelationshipKind, RelationshipBinding> relationships;
    private final Map<OclType.Kind, PropertyBinding> properties;

    private MetamodelMapping(Map<NodeKind, NodeBinding> nodes,
                             Map<RelationshipKind, RelationshipBinding> relationships,
                             Map<OclType.Kind, PropertyBinding> properties) {
        this.nodes = immutableEnumMap(NodeKind.class, nodes);
        this.relationships = immutableEnumMap(RelationshipKind.class, relationships);
        this.properties = immutableEnumMap(OclType.Kind.class, properties);
        requireComplete(NodeKind.values(), this.nodes, "node");
        requireComplete(RelationshipKind.values(), this.relationships, "relationship");
        for (OclType.Kind kind : List.of(OclType.Kind.BOOLEAN, OclType.Kind.INTEGER,
                OclType.Kind.REAL, OclType.Kind.STRING, OclType.Kind.CLASS)) {
            if (!this.properties.containsKey(kind)) {
                throw new IllegalArgumentException("missing property binding for " + kind);
            }
        }
    }

    private static final MetamodelMapping CANONICAL = createCanonical();

    /** Immutable canonical profile, shared by builders and observers. */
    public static MetamodelMapping canonical() {
        return CANONICAL;
    }

    private static MetamodelMapping createCanonical() {
        Map<NodeKind, NodeBinding> nodes = new EnumMap<>(NodeKind.class);
        nodes.put(NodeKind.MODEL, node(GraphModel.Projection.REPOSITORY_CONTROL, "MODEL_ROOT",
                Uml2GraphEncodingContract.Label.MODEL));
        nodes.put(NodeKind.CLASS, node(GraphModel.Projection.SCHEMA, "UML_CLASS",
                Uml2GraphEncodingContract.Label.UML_CLASS));
        nodes.put(NodeKind.ATTRIBUTE, node(GraphModel.Projection.SCHEMA, "ATTRIBUTE_DECLARATION",
                Uml2GraphEncodingContract.Label.ATTRIBUTE));
        nodes.put(NodeKind.OBJECT, node(GraphModel.Projection.INSTANCE, "OBJECT",
                Uml2GraphEncodingContract.Label.OBJECT));
        nodes.put(NodeKind.ASSOCIATION_CLASS_OBJECT,
                new NodeBinding(GraphModel.Projection.INSTANCE, "ASSOCIATION_CLASS_OBJECT",
                        List.of(Uml2GraphEncodingContract.Label.OBJECT,
                                Uml2GraphEncodingContract.Label.ASSOCIATION_CLASS_OBJECT)));
        nodes.put(NodeKind.ATTRIBUTE_VALUE, node(GraphModel.Projection.INSTANCE, "ATTRIBUTE_VALUE",
                Uml2GraphEncodingContract.Label.ATTRIBUTE_VALUE));

        Map<RelationshipKind, RelationshipBinding> relationships =
                new EnumMap<>(RelationshipKind.class);
        relationships.put(RelationshipKind.GENERALIZATION,
                relationship(GraphModel.Projection.SCHEMA, GraphModel.EXTENDS));
        relationships.put(RelationshipKind.CLASS_ATTRIBUTE,
                relationship(GraphModel.Projection.SCHEMA, GraphModel.HAS_ATTRIBUTE));
        relationships.put(RelationshipKind.BINARY_ASSOCIATION,
                relationship(GraphModel.Projection.SCHEMA, GraphModel.ASSOCIATE_WITH));
        relationships.put(RelationshipKind.ASSOCIATION_CLASS_SCHEMA_SOURCE,
                relationship(GraphModel.Projection.SCHEMA, GraphModel.ASSOCIATION_CLASS_SCHEMA_SOURCE));
        relationships.put(RelationshipKind.ASSOCIATION_CLASS_SCHEMA_TARGET,
                relationship(GraphModel.Projection.SCHEMA, GraphModel.ASSOCIATION_CLASS_SCHEMA_TARGET));
        relationships.put(RelationshipKind.ASSOCIATION_CLASS_SOURCE_PARTICIPANT,
                relationship(GraphModel.Projection.INSTANCE,
                        GraphModel.ASSOCIATION_CLASS_SOURCE_PARTICIPANT));
        relationships.put(RelationshipKind.ASSOCIATION_CLASS_TARGET_PARTICIPANT,
                relationship(GraphModel.Projection.INSTANCE,
                        GraphModel.ASSOCIATION_CLASS_TARGET_PARTICIPANT));
        relationships.put(RelationshipKind.OBJECT_TYPING,
                relationship(GraphModel.Projection.TYPING, GraphModel.INSTANCE_OF));
        relationships.put(RelationshipKind.OBJECT_ATTRIBUTE,
                relationship(GraphModel.Projection.INSTANCE, GraphModel.OBJECT_HAS_ATTRIBUTE));
        relationships.put(RelationshipKind.SLOT_TYPING,
                relationship(GraphModel.Projection.TYPING, GraphModel.INSTANCE_OF));
        relationships.put(RelationshipKind.BINARY_LINK,
                relationship(GraphModel.Projection.INSTANCE, GraphModel.LINK_ASSOCIATE_WITH));

        Map<OclType.Kind, PropertyBinding> properties = new EnumMap<>(OclType.Kind.class);
        for (OclType type : List.of(OclType.BOOLEAN, OclType.INTEGER,
                OclType.REAL, OclType.STRING, OclType.clazz("$Class"))) {
            properties.put(type.kind(), new PropertyBinding(
                    GraphValueCodec.PAYLOAD, GraphValueCodec.codecId(type)));
        }
        return new MetamodelMapping(nodes, relationships, properties);
    }

    static String schemaRelationshipType(AssociationKind kind) {
        return switch (kind) {
            case ASSOCIATION -> GraphModel.ASSOCIATE_WITH;
            case AGGREGATION -> GraphModel.AGGREGATES;
            case COMPOSITION -> GraphModel.COMPOSE_OF;
        };
    }

    static String linkRelationshipType(AssociationKind kind) {
        return switch (kind) {
            case ASSOCIATION -> GraphModel.LINK_ASSOCIATE_WITH;
            case AGGREGATION -> GraphModel.LINK_AGGREGATES;
            case COMPOSITION -> GraphModel.LINK_COMPOSE_OF;
        };
    }

    public NodeBinding node(NodeKind kind) {
        return required(nodes, kind, "node");
    }

    public RelationshipBinding relationship(RelationshipKind kind) {
        return required(relationships, kind, "relationship");
    }

    public PropertyBinding property(OclType type) {
        if (type.isCollection()) {
            throw new IllegalArgumentException("collection attributes are outside T_MM");
        }
        return required(properties, type.kind(), "property");
    }

    public Map<NodeKind, NodeBinding> nodes() {
        return nodes;
    }

    public Map<RelationshipKind, RelationshipBinding> relationships() {
        return relationships;
    }

    private static NodeBinding node(GraphModel.Projection projection, String role,
                                    String label) {
        return new NodeBinding(projection, role, List.of(label));
    }

    private static RelationshipBinding relationship(GraphModel.Projection projection,
                                                    String physicalType) {
        return new RelationshipBinding(projection, physicalType);
    }

    private static <E extends Enum<E>, V> Map<E, V> immutableEnumMap(
            Class<E> enumType, Map<E, V> values) {
        EnumMap<E, V> copy = new EnumMap<>(enumType);
        copy.putAll(values);
        return Collections.unmodifiableMap(copy);
    }

    private static <E, V> V required(Map<E, V> map, E key, String family) {
        V value = map.get(key);
        if (value == null) {
            throw new IllegalStateException("missing " + family + " binding for " + key);
        }
        return value;
    }

    private static <E> void requireComplete(E[] values, Map<E, ?> map, String family) {
        for (E value : values) {
            if (!map.containsKey(value)) {
                throw new IllegalArgumentException("missing " + family + " binding for " + value);
            }
        }
    }
}
