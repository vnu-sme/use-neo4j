package org.uet.dse.ocl2cypher.graph;

import java.util.Collections;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import org.uet.dse.ocl2cypher.diagnostics.Result;
import org.uet.dse.ocl2cypher.diagnostics.Stage;
import org.uet.dse.ocl2cypher.source.model.SchemaModel;
import org.uet.dse.ocl2cypher.source.model.UmlAssociation;
import org.uet.dse.ocl2cypher.source.model.UmlAttribute;

/** Instantiates the M2 {@link MetamodelMapping} templates for one M1 schema. */
public final class MetamodelTranslator {

    public record ClassBinding(String semanticSourceKey,
                               MetamodelMapping.NodeBinding declarationNode,
                               MetamodelMapping.NodeBinding objectNode) {
        public ClassBinding {
            Objects.requireNonNull(semanticSourceKey);
            Objects.requireNonNull(declarationNode);
            Objects.requireNonNull(objectNode);
        }
    }

    public record AttributeBinding(String semanticSourceKey,
                                   String ownerClassKey,
                                   MetamodelMapping.NodeBinding declarationNode,
                                   MetamodelMapping.RelationshipBinding ownership,
                                   MetamodelMapping.RelationshipBinding slotOwnership,
                                   MetamodelMapping.RelationshipBinding slotTyping,
                                   MetamodelMapping.PropertyBinding valueProperty) {
        public AttributeBinding {
            Objects.requireNonNull(semanticSourceKey);
            Objects.requireNonNull(ownerClassKey);
            Objects.requireNonNull(declarationNode);
            Objects.requireNonNull(ownership);
            Objects.requireNonNull(slotOwnership);
            Objects.requireNonNull(slotTyping);
            Objects.requireNonNull(valueProperty);
        }
    }

    public record AssociationClassBinding(
                                          MetamodelMapping.RelationshipBinding schemaSource,
                                          MetamodelMapping.RelationshipBinding schemaTarget,
                                          MetamodelMapping.NodeBinding objectNode,
                                          MetamodelMapping.RelationshipBinding sourceParticipant,
                                          MetamodelMapping.RelationshipBinding targetParticipant) {
        public AssociationClassBinding {
            Objects.requireNonNull(schemaSource);
            Objects.requireNonNull(schemaTarget);
            Objects.requireNonNull(objectNode);
            Objects.requireNonNull(sourceParticipant);
            Objects.requireNonNull(targetParticipant);
        }
    }

    public record QualifierBinding(int index,
                                   UmlAssociation.QualifierEnd end,
                                   String name,
                                   org.uet.dse.ocl2cypher.runtime.OclType declaredType,
                                   String storageProperty,
                                   boolean finiteDomainComplete) {
        public QualifierBinding {
            if (index < 0) throw new IllegalArgumentException("negative qualifier index");
            Objects.requireNonNull(end);
            Objects.requireNonNull(name);
            Objects.requireNonNull(declaredType);
            Objects.requireNonNull(storageProperty);
        }
    }

    public record AssociationBinding(String semanticSourceKey,
                                     MetamodelMapping.RelationshipBinding declaration,
                                     MetamodelMapping.RelationshipBinding link,
                                     List<QualifierBinding> qualifiers,
                                     Optional<AssociationClassBinding> associationClass) {
        public AssociationBinding {
            Objects.requireNonNull(semanticSourceKey);
            Objects.requireNonNull(declaration);
            Objects.requireNonNull(link);
            qualifiers = List.copyOf(qualifiers);
            associationClass = Objects.requireNonNull(associationClass);
        }
    }

    /** A closed, deterministic catalogue for one schema model. */
    public record Catalogue(String modelKey,
                            MetamodelMapping mapping,
                            Map<String, ClassBinding> classes,
                            Map<String, AttributeBinding> attributes,
                            Map<String, AssociationBinding> associations) {
        public Catalogue {
            Objects.requireNonNull(modelKey);
            Objects.requireNonNull(mapping);
            classes = immutableLinked(classes);
            attributes = immutableLinked(attributes);
            associations = immutableLinked(associations);
        }

        public ClassBinding clazz(String key) {
            ClassBinding binding = classes.get(key);
            if (binding == null) {
                throw new IllegalArgumentException("class is outside catalogue: " + key);
            }
            return binding;
        }

        public AttributeBinding attribute(String key) {
            AttributeBinding binding = attributes.get(key);
            if (binding == null) {
                throw new IllegalArgumentException("attribute is outside catalogue: " + key);
            }
            return binding;
        }

        public AssociationBinding association(String key) {
            AssociationBinding binding = associations.get(key);
            if (binding == null) {
                throw new IllegalArgumentException("association is outside catalogue: " + key);
            }
            return binding;
        }
    }

    private MetamodelTranslator() {
    }

    public static Result<Catalogue> translate(SchemaModel schema) {
        return translate(MetamodelMapping.canonical(), schema);
    }

    static Result<Catalogue> translate(MetamodelMapping mapping, SchemaModel schema) {
        Objects.requireNonNull(mapping, "mapping");
        Objects.requireNonNull(schema, "schema");
        if (schema.hasInheritanceCycle()) {
            return failure("MM_INVALID_GENERALIZATION",
                    "schema inheritance relation contains a cycle");
        }

        Map<String, ClassBinding> classes = new LinkedHashMap<>();
        for (var classifier : schema.classes()) {
            for (String superclass : classifier.directSuperclassKeys()) {
                if (!schema.hasClass(superclass)) {
                    return failure("MM_INVALID_GENERALIZATION",
                            "superclass is not in schema: " + classifier.key()
                                    + " -> " + superclass);
                }
            }
            classes.put(classifier.key(), new ClassBinding(
                    classifier.key(),
                    mapping.node(MetamodelMapping.NodeKind.CLASS),
                    mapping.node(classifier.isAssociationClass()
                            ? MetamodelMapping.NodeKind.ASSOCIATION_CLASS_OBJECT
                            : MetamodelMapping.NodeKind.OBJECT)));
        }

        Map<String, AttributeBinding> attributes = new LinkedHashMap<>();
        for (UmlAttribute attribute : schema.attributes()) {
            if (!schema.hasClass(attribute.ownerClassKey())) {
                return failure("MM_INCOMPLETE_OBSERVER_CATALOGUE",
                        "attribute owner is not in schema: " + attribute.key());
            }
            try {
                attributes.put(attribute.key(), new AttributeBinding(
                        attribute.key(), attribute.ownerClassKey(),
                        mapping.node(MetamodelMapping.NodeKind.ATTRIBUTE),
                        mapping.relationship(MetamodelMapping.RelationshipKind.CLASS_ATTRIBUTE),
                        mapping.relationship(MetamodelMapping.RelationshipKind.OBJECT_ATTRIBUTE),
                        mapping.relationship(MetamodelMapping.RelationshipKind.SLOT_TYPING),
                        mapping.property(attribute.declaredType())));
            } catch (IllegalArgumentException unsupported) {
                return failure("MM_UNSUPPORTED_VALUE_TYPE", unsupported.getMessage());
            }
        }

        Map<String, AssociationBinding> associations = new LinkedHashMap<>();
        for (UmlAssociation association : schema.associations()) {
            if (!schema.hasClass(association.sourceClassKey())
                    || !schema.hasClass(association.targetClassKey())) {
                return failure("MM_AMBIGUOUS_ASSOCIATION_END",
                        "association endpoint class is not in schema: " + association.key());
            }
            if (!validMultiplicity(association.sourceLower(), association.sourceUpper())
                    || !validMultiplicity(association.targetLower(), association.targetUpper())) {
                return failure("MM_INVALID_MULTIPLICITY",
                        "invalid multiplicity on association: " + association.key());
            }
            List<QualifierBinding> qualifiers = new ArrayList<>();
            Result<List<QualifierBinding>> sourceQualifierBindings = qualifierBindings(
                    mapping, association, association.sourceEndQualifiers(),
                    UmlAssociation.QualifierEnd.SOURCE,
                    Uml2GraphEncodingContract.Property.qualifierPrefix(true));
            if (sourceQualifierBindings.isFailure()) return Result.failure(
                    sourceQualifierBindings.primaryDiagnostic());
            qualifiers.addAll(sourceQualifierBindings.value());
            Result<List<QualifierBinding>> targetQualifierBindings = qualifierBindings(
                    mapping, association, association.targetEndQualifiers(),
                    UmlAssociation.QualifierEnd.TARGET,
                    Uml2GraphEncodingContract.Property.qualifierPrefix(false));
            if (targetQualifierBindings.isFailure()) return Result.failure(
                    targetQualifierBindings.primaryDiagnostic());
            qualifiers.addAll(targetQualifierBindings.value());

            var declaration = withPhysicalType(mapping.relationship(
                    MetamodelMapping.RelationshipKind.BINARY_ASSOCIATION),
                    MetamodelMapping.schemaRelationshipType(association.associationKind()));
            var link = withPhysicalType(mapping.relationship(
                    MetamodelMapping.RelationshipKind.BINARY_LINK),
                    MetamodelMapping.linkRelationshipType(association.associationKind()));
            Optional<AssociationClassBinding> associationClass = Optional.empty();
            var classifier = schema.clazz(association.key());
            if (classifier != null && classifier.isAssociationClass()) {
                var node = mapping.node(MetamodelMapping.NodeKind.ASSOCIATION_CLASS_OBJECT);
                associationClass = Optional.of(new AssociationClassBinding(
                        mapping.relationship(MetamodelMapping.RelationshipKind
                                .ASSOCIATION_CLASS_SCHEMA_SOURCE),
                        mapping.relationship(MetamodelMapping.RelationshipKind
                                .ASSOCIATION_CLASS_SCHEMA_TARGET),
                        node,
                        mapping.relationship(MetamodelMapping.RelationshipKind
                                .ASSOCIATION_CLASS_SOURCE_PARTICIPANT),
                        mapping.relationship(MetamodelMapping.RelationshipKind
                                .ASSOCIATION_CLASS_TARGET_PARTICIPANT)));
            }
            associations.put(association.key(), new AssociationBinding(
                    association.key(), declaration, link, qualifiers,
                    associationClass));
        }
        return Result.success(new Catalogue(schema.modelKey(), mapping,
                classes, attributes, associations));
    }

    private static boolean validMultiplicity(int lower, int upper) {
        return lower >= 0 && (upper == -1 || upper >= lower);
    }

    private static Result<List<QualifierBinding>> qualifierBindings(
            MetamodelMapping mapping, UmlAssociation association,
            List<org.uet.dse.ocl2cypher.source.model.UmlQualifier> declarations,
            UmlAssociation.QualifierEnd end, String prefix) {
        Set<String> names = new HashSet<>();
        List<QualifierBinding> result = new ArrayList<>();
        for (int index = 0; index < declarations.size(); index++) {
            var qualifier = declarations.get(index);
            if (!names.add(qualifier.name())) {
                return Result.failure(Stage.T_MM, "MM_AMBIGUOUS_ASSOCIATION_END",
                        "duplicate qualifier on " + end.name().toLowerCase()
                                + " end of association " + association.key()
                                + ": " + qualifier.name());
            }
            // UmlQualifier already rejects non-atomic types, so no codec check is needed here.
            result.add(new QualifierBinding(index, end, qualifier.name(),
                    qualifier.declaredType(), prefix + index, qualifier.finiteDomainComplete()));
        }
        return Result.success(List.copyOf(result));
    }

    private static MetamodelMapping.RelationshipBinding withPhysicalType(
            MetamodelMapping.RelationshipBinding binding, String physicalType) {
        return new MetamodelMapping.RelationshipBinding(binding.projection(), physicalType);
    }

    private static Result<Catalogue> failure(String code, String message) {
        return Result.failure(Stage.T_MM, code, message);
    }

    private static <K, V> Map<K, V> immutableLinked(Map<K, V> source) {
        return Collections.unmodifiableMap(new LinkedHashMap<>(source));
    }
}
