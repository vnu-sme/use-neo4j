package org.uet.dse.ocl2cypher.execution;

import java.util.*;
import org.uet.dse.ocl2cypher.cypher.CypherArtifacts;
import org.uet.dse.ocl2cypher.runtime.*;

/** Independent decoder used only to check internal tagged-carrier construction. */
final class TaggedCarrierDecoder {
    private TaggedCarrierDecoder() { }

    static OclValue decodeTagged(Object raw, OclType expectedType) {
        if (!(raw instanceof Map<?, ?> map)) {
            throw new IllegalArgumentException("tagged OCL value must be a map");
        }
        Object bottomRaw = map.get("__oclBottom");
        if (!(bottomRaw instanceof Boolean bottom)) {
            throw new IllegalArgumentException("tagged OCL value lacks Boolean __oclBottom");
        }
        Object encodedTypeRaw = map.get(CypherArtifacts.OCL_TYPE);
        if (!(encodedTypeRaw instanceof String encodedType)) {
            throw new IllegalArgumentException("tagged OCL value lacks String __oclType");
        }
        String expectedTag = CypherArtifacts.carrierTypeTag(expectedType, bottom);
        if (!expectedTag.equals(encodedType)) {
            throw new IllegalArgumentException("tagged type mismatch: expected " + expectedTag
                    + ", found " + encodedType);
        }
        if (bottom) {
            if (expectedType.isCollection()) {
                requireExactCarrierKeys(map, Set.of(CypherArtifacts.OCL_BOTTOM,
                        CypherArtifacts.OCL_KIND, CypherArtifacts.OCL_TYPE,
                        CypherArtifacts.OCL_ITEMS));
                String expectedKind = expectedType.kind() == OclType.Kind.SET ? "SET" : "BAG";
                if (!expectedKind.equals(map.get(CypherArtifacts.OCL_KIND))) {
                    throw new IllegalArgumentException("bottom collection kind mismatch");
                }
                Object rawItems = map.get(CypherArtifacts.OCL_ITEMS);
                if (!(rawItems instanceof List<?> items) || !items.isEmpty()) {
                    throw new IllegalArgumentException(
                            "bottom collection must have empty __oclItems");
                }
            } else {
                requireExactCarrierKeys(map, Set.of(CypherArtifacts.OCL_BOTTOM,
                        CypherArtifacts.OCL_TYPE, CypherArtifacts.OCL_VALUE));
                if (map.get(CypherArtifacts.OCL_VALUE) != null) {
                    throw new IllegalArgumentException(
                            "bottom scalar must have null __oclValue");
                }
            }
            return new OclValue.BottomValue(expectedType);
        }
        if (expectedType.isCollection()) {
            requireExactCarrierKeys(map, Set.of(CypherArtifacts.OCL_BOTTOM,
                    CypherArtifacts.OCL_KIND, CypherArtifacts.OCL_TYPE,
                    CypherArtifacts.OCL_ITEMS));
            String expectedKind = expectedType.kind() == OclType.Kind.SET ? "SET" : "BAG";
            if (!expectedKind.equals(map.get(CypherArtifacts.OCL_KIND))) {
                throw new IllegalArgumentException("tagged collection kind mismatch");
            }
            Object rawItems = map.get(CypherArtifacts.OCL_ITEMS);
            if (!(rawItems instanceof List<?> items)) {
                throw new IllegalArgumentException("tagged collection lacks __oclItems list");
            }
            List<OclValue> decoded = items.stream()
                    .map(item -> decodeTagged(item, expectedType.elementType()))
                    .toList();
            if (expectedType.kind() == OclType.Kind.SET) {
                requireUniqueSetItems(decoded,
                        "tagged Set contains a duplicate under typed OCL equality");
                return new OclValue.SetValue(expectedType, decoded);
            }
            return new OclValue.BagValue(expectedType, decoded);
        }
        requireExactCarrierKeys(map, Set.of(CypherArtifacts.OCL_BOTTOM,
                CypherArtifacts.OCL_TYPE, CypherArtifacts.OCL_VALUE));
        Object payload = map.get(CypherArtifacts.OCL_VALUE);
        if (payload == null) {
            throw new IllegalArgumentException("defined tagged value has null payload");
        }
        return switch (expectedType.kind()) {
            case BOOLEAN -> {
                if (!(payload instanceof Boolean value)) {
                    throw new IllegalArgumentException("Boolean payload expected");
                }
                yield new OclValue.BooleanValue(OclType.BOOLEAN,
                        value ? OclValue.BooleanValue.Bool3.TRUE
                                : OclValue.BooleanValue.Bool3.FALSE);
            }
            case INTEGER -> {
                if (payload instanceof java.math.BigInteger bi) {
                    if (bi.compareTo(java.math.BigInteger.valueOf(Long.MIN_VALUE)) < 0
                            || bi.compareTo(java.math.BigInteger.valueOf(Long.MAX_VALUE)) > 0) {
                        throw new IllegalArgumentException(
                                "Integer payload lies outside signed Cypher INT64");
                    }
                    yield new OclValue.IntegerValue(bi);
                }
                if (payload instanceof Long || payload instanceof Integer
                        || payload instanceof Short || payload instanceof Byte) {
                    yield new OclValue.IntegerValue(
                            java.math.BigInteger.valueOf(((Number) payload).longValue()));
                }
                throw new IllegalArgumentException(
                        "Integer payload must be an integral type, found "
                                + payload.getClass().getSimpleName() + ": " + payload);
            }
            case REAL -> {
                if (payload instanceof java.math.BigDecimal bd) {
                    requireExactFiniteBinary64(bd);
                    yield new OclValue.RealValue(bd);
                }
                if (payload instanceof Double d) {
                    if (!Double.isFinite(d)) {
                        throw new IllegalArgumentException(
                                "Real payload must be finite, found " + d);
                    }
                    requireExactFiniteBinary64(java.math.BigDecimal.valueOf(d));
                    yield new OclValue.RealValue(java.math.BigDecimal.valueOf(d));
                }
                if (payload instanceof Float f) {
                    if (!Float.isFinite(f)) {
                        throw new IllegalArgumentException(
                                "Real payload must be finite, found " + f);
                    }
                    java.math.BigDecimal value = java.math.BigDecimal.valueOf(f.doubleValue());
                    requireExactFiniteBinary64(value);
                    yield new OclValue.RealValue(value);
                }
                throw new IllegalArgumentException(
                        "Real payload must be Double/Float/BigDecimal, found "
                                + payload.getClass().getSimpleName() + ": " + payload);
            }
            case STRING -> {
                if (!(payload instanceof String value)) {
                    throw new IllegalArgumentException("String payload expected");
                }
                yield new OclValue.StringValue(value);
            }
            case CLASS -> {
                if (!(payload instanceof String value) || value.isEmpty()) {
                    throw new IllegalArgumentException(
                            "Object payload must be a non-empty stable id");
                }
                yield new OclValue.ObjectValue(expectedType, value);
            }
            case SET, BAG -> throw new IllegalStateException("collection handled above");
        };
    }

    private static void requireUniqueSetItems(List<OclValue> items, String message) {
        for (int i = 0; i < items.size(); i++) {
            for (int j = i + 1; j < items.size(); j++) {
                if (OclEquality.equal(items.get(i), items.get(j)) == OclEquality.BoolKind.TRUE) {
                    throw new IllegalArgumentException(message);
                }
            }
        }
    }

    private static void requireExactCarrierKeys(Map<?, ?> map, Set<String> expected) {
        if (!map.keySet().equals(expected)) {
            throw new IllegalArgumentException("tagged carrier keys mismatch: expected "
                    + expected + ", found " + map.keySet());
        }
    }

    private static void requireExactFiniteBinary64(java.math.BigDecimal value) {
        double encoded = value.doubleValue();
        if (!Double.isFinite(encoded)
                || new java.math.BigDecimal(encoded).compareTo(value) != 0) {
            throw new IllegalArgumentException(
                    "Real payload is not exactly representable as finite binary64: " + value);
        }
    }
}
