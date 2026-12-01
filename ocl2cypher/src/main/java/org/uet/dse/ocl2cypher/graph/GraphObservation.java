package org.uet.dse.ocl2cypher.graph;

import java.util.ArrayList;
import java.util.List;
import org.uet.dse.ocl2cypher.source.model.SchemaModel;
import org.uet.dse.ocl2cypher.source.model.UmlAttribute;

/** Graph reads shared by representation checks, numeric admission and parameter binding. */
public final class GraphObservation {

    private GraphObservation() {
    }

    /** Defined snapshot slot belonging to one resolved attribute declaration. */
    public static boolean isDefinedAttributeValue(GraphModel.Node node, String attributeKey) {
        return "ATTRIBUTE_VALUE".equals(node.observationRole())
                && attributeKey.equals(node.properties().get("attributeKey"))
                && GraphValueCodec.DEFINED.equals(
                        node.properties().get(GraphValueCodec.VALUE_STATE));
    }

    /** Payloads of the defined slots of one attribute, in graph order. */
    public static List<String> definedPayloads(GraphModel graph, String attributeKey) {
        List<String> payloads = new ArrayList<>();
        for (GraphModel.Node node : graph.nodes()) {
            if (isDefinedAttributeValue(node, attributeKey)) {
                payloads.add(node.properties().get(GraphValueCodec.PAYLOAD));
            }
        }
        return payloads;
    }

    /** DIRECT_TYPE observer: the unique InstanceOf target labelled UmlClass. */
    public static String directType(GraphModel g, String objectStableId) {
        String objKey = GraphKey.object(g.modelKey(), objectStableId);
        String typingType = MetamodelMapping.canonical().relationship(
                MetamodelMapping.RelationshipKind.OBJECT_TYPING).physicalType();
        String found = null;
        for (var r : g.outgoing(objKey, typingType)) {
            var target = g.node(r.targetKey());
            if (!target.labels().contains(Uml2GraphEncodingContract.Label.UML_CLASS)) continue;
            String current = target.properties().get("classKey");
            if (found != null) {
                throw new IllegalStateException("G_SOURCE_WF: object has multiple direct types "
                        + objectStableId);
            }
            found = current;
        }
        if (found != null) {
            return found;
        }
        throw new IllegalStateException("G_SOURCE_WF: object without direct type " + objectStableId);
    }

    /** Deterministic lookup shared by graph observation and representation checks. */
    static UmlAttribute nearestAttribute(SchemaModel sm, String classKey, String name) {
        UmlAttribute attr = sm.attribute(classKey, name);
        if (attr != null) {
            return attr;
        }
        var klass = sm.clazz(classKey);
        if (klass != null) {
            for (String sup : klass.directSuperclassKeys()) {
                attr = nearestAttribute(sm, sup, name);
                if (attr != null) {
                    return attr;
                }
            }
        }
        return null;
    }
}
