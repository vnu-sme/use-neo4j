package org.uet.dse.ocl2cypher.graph;

import java.util.Objects;

/** Canonical, model-scoped and injectively decodable keys for graph elements. */
public final class GraphKey {

    public enum Kind {
        MODEL,
        CLASS,
        ATTRIBUTE,
        ASSOCIATION,
        GENERALIZATION,
        CLASS_ATTRIBUTE,
        ASSOCIATION_END,
        OBJECT,
        OBJECT_TYPING,
        SLOT,
        SLOT_OWNERSHIP,
        SLOT_TYPING,
        LINK,
        ASSOCIATION_CLASS_PARTICIPANT
    }

    private static final String VERSION = Uml2GraphEncodingContract.KEY_VERSION;

    private GraphKey() {
    }

    public static String of(String modelKey, Kind kind, String... components) {
        Objects.requireNonNull(modelKey, "modelKey");
        Objects.requireNonNull(kind, "kind");
        StringBuilder out = new StringBuilder();
        append(out, VERSION);
        append(out, modelKey);
        append(out, kind.name());
        for (String component : components) {
            append(out, Objects.requireNonNull(component, "key component"));
        }
        return out.toString();
    }

    public static String model(String modelKey) {
        return of(modelKey, Kind.MODEL, modelKey);
    }

    public static String clazz(String modelKey, String classKey) {
        return of(modelKey, Kind.CLASS, classKey);
    }

    public static String attribute(String modelKey, String attributeKey) {
        return of(modelKey, Kind.ATTRIBUTE, attributeKey);
    }

    public static String association(String modelKey, String associationKey) {
        return of(modelKey, Kind.ASSOCIATION, associationKey);
    }

    public static String object(String modelKey, String objectId) {
        return of(modelKey, Kind.OBJECT, objectId);
    }

    public static String slot(String modelKey, String objectId, String attributeKey) {
        return of(modelKey, Kind.SLOT, objectId, attributeKey);
    }

    private static void append(StringBuilder out, String value) {
        out.append(value.length()).append(':').append(value);
    }
}
