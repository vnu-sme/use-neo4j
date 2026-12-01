package org.uet.dse.ocl2cypher.graph;

import java.math.BigDecimal;
import java.math.BigInteger;
import java.util.Map;
import java.util.Objects;
import org.uet.dse.ocl2cypher.runtime.Boolean3;
import org.uet.dse.ocl2cypher.runtime.OclType;
import org.uet.dse.ocl2cypher.runtime.OclValue;

/**
 * Inverse of {@link GraphValueCodec#encode}: reads one encoded slot back into a
 * runtime value. Only the test observers and post-checks need this direction.
 */
final class GraphValueDecoder {
    private GraphValueDecoder() {
    }

    static OclValue decode(OclType declared, Map<String, String> properties) {
        Objects.requireNonNull(declared, "declared type");
        Objects.requireNonNull(properties, "slot properties");
        String expectedCodec = GraphValueCodec.codecId(declared);
        String actualCodec = properties.get(GraphValueCodec.CODEC_ID);
        if (!expectedCodec.equals(actualCodec)) {
            throw new GraphValueCodec.CodecException("G_CODEC_ID", "expected codec " + expectedCodec
                    + ", found " + actualCodec);
        }
        String actualType = properties.get(GraphValueCodec.VALUE_TYPE);
        if (!declared.toString().equals(actualType)) {
            throw new GraphValueCodec.CodecException("G_CODEC_TYPE", "expected type tag " + declared
                    + ", found " + actualType);
        }
        String state = properties.get(GraphValueCodec.VALUE_STATE);
        if (GraphValueCodec.BOTTOM.equals(state)) {
            if (properties.containsKey(GraphValueCodec.PAYLOAD)) {
                throw new GraphValueCodec.CodecException("G_CODEC_BOTTOM_PAYLOAD", "bottom slot must not carry a payload");
            }
            return new OclValue.BottomValue(declared);
        }
        if (!GraphValueCodec.DEFINED.equals(state)) {
            throw new GraphValueCodec.CodecException("G_CODEC_STATE", "unknown or missing value state: " + state);
        }
        if (!properties.containsKey(GraphValueCodec.PAYLOAD)) {
            throw new GraphValueCodec.CodecException("G_CODEC_MISSING_PAYLOAD", "defined slot has no payload");
        }
        String payload = properties.get(GraphValueCodec.PAYLOAD);
        try {
            return switch (declared.kind()) {
                case BOOLEAN -> switch (payload) {
                    case "true" -> Boolean3.TRUE;
                    case "false" -> Boolean3.FALSE;
                    default -> throw new GraphValueCodec.CodecException("G_CODEC_BOOLEAN",
                            "Boolean payload must be canonical true or false");
                };
                case INTEGER -> new OclValue.IntegerValue(new BigInteger(payload));
                case REAL -> new OclValue.RealValue(new BigDecimal(payload));
                case STRING -> new OclValue.StringValue(payload);
                case CLASS -> new OclValue.ObjectValue(declared, payload);
                case SET, BAG -> throw new GraphValueCodec.CodecException("G_CODEC_UNSUPPORTED_TYPE",
                        "collection-valued attributes are outside the graph codec profile");
            };
        } catch (NumberFormatException e) {
            throw new GraphValueCodec.CodecException("G_CODEC_NUMBER", "invalid " + declared + " payload: " + payload);
        }
    }

}
