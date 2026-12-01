package org.uet.dse.ocl2cypher.graph;

import java.util.ArrayList;
import java.util.List;
import java.util.Objects;

/**
 * Inverse of {@link GraphKey#of}: splits a length-prefixed graph key back into
 * its version, model, kind and components. Used by the key-injectivity tests
 * and the graph-encoding post-checks.
 */
public final class GraphKeyDecoder {
    private GraphKeyDecoder() {
    }

    public record Decoded(String modelKey, GraphKey.Kind kind, List<String> components) {
        public Decoded {
            Objects.requireNonNull(modelKey);
            Objects.requireNonNull(kind);
            components = List.copyOf(components);
        }
    }

    public static Decoded decode(String encoded) {
        Objects.requireNonNull(encoded, "encoded key");
        List<String> parts = new ArrayList<>();
        int cursor = 0;
        while (cursor < encoded.length()) {
            int colon = encoded.indexOf(':', cursor);
            if (colon == -1 || colon == cursor) {
                throw new IllegalArgumentException("malformed length-prefixed graph key");
            }
            String digits = encoded.substring(cursor, colon);
            if (!digits.chars().allMatch(Character::isDigit)) {
                throw new IllegalArgumentException("malformed graph-key length");
            }
            int length;
            try {
                length = Integer.parseInt(digits);
            } catch (NumberFormatException tooLarge) {
                throw new IllegalArgumentException("graph-key component is too large", tooLarge);
            }
            int start = colon + 1;
            int end = start + length;
            if (length < 0 || end < start || end > encoded.length()) {
                throw new IllegalArgumentException("truncated graph-key component");
            }
            parts.add(encoded.substring(start, end));
            cursor = end;
        }
        if (parts.size() < 3 || !Uml2GraphEncodingContract.KEY_VERSION.equals(parts.get(0))) {
            throw new IllegalArgumentException("unsupported graph-key version");
        }
        GraphKey.Kind kind;
        try {
            kind = GraphKey.Kind.valueOf(parts.get(2));
        } catch (IllegalArgumentException unknownKind) {
            throw new IllegalArgumentException("unknown graph-key kind", unknownKind);
        }
        return new Decoded(parts.get(1), kind, parts.subList(3, parts.size()));
    }

    public static boolean isKind(String encoded, GraphKey.Kind kind) {
        try {
            return decode(encoded).kind() == kind;
        } catch (IllegalArgumentException malformed) {
            return false;
        }
    }

    /**
     * Decode and check the closed canonical key shape used by graph artifacts.
     * The graph-encoding post-check applies it to every key of a built graph.
     */
    public static Decoded requireCanonical(String encoded, String expectedModelKey) {
        Decoded decoded = decode(encoded);
        if (!Objects.equals(expectedModelKey, decoded.modelKey())) {
            throw new IllegalArgumentException("graph key belongs to model '"
                    + decoded.modelKey() + "', expected '" + expectedModelKey + "'");
        }
        int expected = expectedComponentCount(decoded.kind());
        if (decoded.components().size() != expected) {
            throw new IllegalArgumentException("graph key kind " + decoded.kind()
                    + " requires " + expected + " component(s), found "
                    + decoded.components().size());
        }
        return decoded;
    }

    public static int expectedComponentCount(GraphKey.Kind kind) {
        return switch (Objects.requireNonNull(kind, "kind")) {
            case MODEL, CLASS, ATTRIBUTE, ASSOCIATION, OBJECT, OBJECT_TYPING -> 1;
            case GENERALIZATION, CLASS_ATTRIBUTE, ASSOCIATION_END, SLOT,
                    SLOT_OWNERSHIP, SLOT_TYPING, LINK,
                    ASSOCIATION_CLASS_PARTICIPANT -> 2;
        };
    }
}
