package org.uet.dse.ocl2cypher.graph;

import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

class GraphModelAdjacencyTest {
    private static GraphModel graph() {
        var graph = new GraphModel("model");
        for (String key : List.of("a", "b", "c")) graph.addNode(new GraphModel.Node(
                key, "model", GraphModel.Projection.INSTANCE, "OBJECT", List.of("Object"),
                Map.of("modelKey", "model")));
        return graph;
    }

    private static GraphModel.Relationship edge(String key, String source, String target) {
        return new GraphModel.Relationship(key, "model", GraphModel.Projection.INSTANCE,
                "LINK", source, target, Map.of("modelKey", "model"));
    }

    @Test
    void keepsDirectionOrderParallelOccurrencesAndDetachedResults() {
        var graph = graph();
        var first = edge("first", "a", "b");
        var second = edge("second", "a", "b");
        var loop = edge("loop", "a", "a");
        graph.addRelationship(first);
        graph.addRelationship(second);
        graph.addRelationship(loop);

        assertEquals(List.of(first, second, loop), graph.outgoing("a", "LINK"));
        assertEquals(List.of(first, second), graph.incoming("b", "LINK"));
        assertEquals(List.of(loop), graph.incoming("a", "LINK"));
        graph.outgoing("a", "LINK").clear();
        assertEquals(3, graph.outgoing("a", "LINK").size());
        assertTrue(graph.outgoing("a", "other").isEmpty());
    }

    @Test
    void rebuildsAfterRemovalAndSameSizeReplacementThroughExistingApis() {
        var graph = graph();
        var first = edge("first", "a", "b");
        var second = edge("second", "a", "c");
        graph.addRelationship(first);
        graph.addRelationship(second);
        assertEquals(2, graph.outgoing("a", "LINK").size());

        graph.relationships().remove(first);
        assertEquals(List.of(second), graph.outgoing("a", "LINK"));
        graph.relationships().remove(second);
        var replacement = edge("replacement", "b", "c");
        graph.addRelationship(replacement);
        assertTrue(graph.outgoing("a", "LINK").isEmpty());
        assertEquals(List.of(replacement), graph.incoming("c", "LINK"));

        graph.relationships().clear();
        assertTrue(graph.incoming("c", "LINK").isEmpty());
    }
}
