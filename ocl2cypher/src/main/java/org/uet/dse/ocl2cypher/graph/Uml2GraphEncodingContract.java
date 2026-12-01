package org.uet.dse.ocl2cypher.graph;

import java.util.List;

/**
 * Closed physical contract for the canonical binary-UML graph profile.
 *
 * <p>Producers, observers and the Neo4j adapter share this vocabulary.
 * Version 7.5 uses InstanceOf for both object and slot typing, distinguished
 * by endpoint labels, and codec identifiers without version suffixes.
 */
public final class Uml2GraphEncodingContract {

    public static final String PROFILE = "ocl2cypher-canonical";
    public static final String VERSION = "7.5";
    public static final String KEY_VERSION = "GraphKey-v1";

    public static final class Label {
        public static final String MODEL = "Model";
        public static final String UML_CLASS = "UmlClass";
        public static final String ATTRIBUTE = "Attribute";
        public static final String OBJECT = "Object";
        public static final String ASSOCIATION_CLASS_OBJECT = "AssociationClassObject";
        public static final String ATTRIBUTE_VALUE = "AttributeValue";

        private Label() {
        }
    }

    public static final class Relationship {
        public static final String INSTANCE_OF = "InstanceOf";
        public static final String HAS_ATTRIBUTE = "HasAttribute";
        public static final String OBJECT_HAS_ATTRIBUTE = "ObjectHasAttribute";
        public static final String EXTENDS = "Extends";
        public static final String ASSOCIATE_WITH = "AssociateWith";
        public static final String AGGREGATES = "Aggregates";
        public static final String COMPOSE_OF = "ComposeOf";
        public static final String ASSOCIATION_CLASS_SCHEMA_SOURCE = "sourceAssoClass";
        public static final String ASSOCIATION_CLASS_SCHEMA_TARGET = "targetAssoClass";
        public static final String LINK_ASSOCIATE_WITH = "LinkAssociateWith";
        public static final String LINK_AGGREGATES = "LinkAggregates";
        public static final String LINK_COMPOSE_OF = "LinkComposeOf";
        public static final String ASSOCIATION_CLASS_SOURCE_PARTICIPANT =
                "AssociationClassSourceParticipant";
        public static final String ASSOCIATION_CLASS_TARGET_PARTICIPANT =
                "AssociationClassTargetParticipant";

        private Relationship() {
        }
    }

    public static final class Property {
        public static final String MODEL_KEY = "modelKey";
        public static final String ENCODING_PROFILE = "encodingProfile";
        public static final String ENCODING_VERSION = "encodingVersion";
        public static final String CLASS_KEY = "classKey";
        public static final String ATTRIBUTE_KEY = "attributeKey";
        public static final String OBJECT_KEY = "objectKey";
        public static final String SLOT_KEY = "slotKey";
        public static final String USE_ID = "use_id";
        public static final String LINK_KEY = "linkKey";
        public static final String ASSOCIATION_KEY = "associationKey";
        public static final String ASSOCIATION_NAME = "associationName";
        public static final String ASSOCIATION_KIND = "associationKind";
        public static final String SOURCE_CLASS_KEY = "sourceClassKey";
        public static final String SOURCE_ROLE = "sourceRole";
        public static final String SOURCE_LOWER = "sourceLower";
        public static final String SOURCE_UPPER = "sourceUpper";
        public static final String TARGET_CLASS_KEY = "targetClassKey";
        public static final String TARGET_ROLE = "targetRole";
        public static final String TARGET_LOWER = "targetLower";
        public static final String TARGET_UPPER = "targetUpper";
        public static final String ORDERED = "ordered";
        public static final String UNIQUE = "unique";
        public static final String QUALIFIER_END = "qualifierEnd";
        public static final String SOURCE_QUALIFIER_COUNT = "sourceQualifierCount";
        public static final String TARGET_QUALIFIER_COUNT = "targetQualifierCount";
        public static final String IS_ASSOCIATION_CLASS = "isAssociationClass";

        /** Prefix of the per-qualifier properties of the source or the target end. */
        public static String qualifierPrefix(boolean sourceEnd) {
            return sourceEnd ? "sourceQualifier::" : "targetQualifier::";
        }
        public static final String ASSOCIATION_CLASS_OBJECT_KEY = "associationClassObjectKey";

        private Property() {
        }
    }

    public static final class Codec {
        public static final String VALUE_STATE = "valueState";
        public static final String VALUE_TYPE = "valueType";
        public static final String CODEC_ID = "codecId";
        public static final String PAYLOAD = "value";
        public static final String DEFINED = "DEFINED";
        public static final String BOTTOM = "BOTTOM";
        public static final String BOOLEAN = "ocl-boolean";
        public static final String INTEGER = "ocl-integer-decimal";
        public static final String REAL = "ocl-real-decimal";
        public static final String STRING = "ocl-string";
        public static final String OBJECT_REFERENCE = "ocl-object-reference";

        private Codec() {
        }
    }

    private Uml2GraphEncodingContract() { }

    static String simpleClassLabel(String qualifiedName) {
        String label = qualifiedName;
        for (String separator : List.of("::", "/", "#", ".")) {
            int index = label.lastIndexOf(separator);
            if (index >= 0 && index + separator.length() < label.length()) {
                label = label.substring(index + separator.length());
            }
        }
        return label.isBlank() ? "Object" : label;
    }
}
