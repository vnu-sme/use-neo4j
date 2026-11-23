package org.uet.dse.ocl2cypher.plugin.ui;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.awt.Point;
import java.awt.event.MouseEvent;
import java.awt.event.MouseWheelEvent;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.Test;
import javax.swing.SwingUtilities;
import org.uet.dse.ocl2cypher.graph.GraphModel;

class Ocl2CypherDialogGraphViewTest {

    @Test
    void startsWithSchemaAndRevealsOnlyDirectNeighbours() {
        GraphModel graph = new GraphModel("FamiliesValidation");
        graph.addNode(node("class/Family", GraphModel.Projection.SCHEMA,
                List.of("UmlClass")));
        graph.addNode(node("class/Member", GraphModel.Projection.SCHEMA,
                List.of("UmlClass")));
        graph.addNode(node("attribute/Family/name", GraphModel.Projection.SCHEMA,
                List.of("Attribute")));
        graph.addNode(node("object/homer", GraphModel.Projection.INSTANCE,
                List.of("Object", "FamilyMember")));
        graph.addNode(node("slot/homer/name", GraphModel.Projection.INSTANCE,
                List.of("AttributeValue")));
        graph.addRelationship(relationship("association", GraphModel.Projection.SCHEMA,
                "class/Family", "class/Member"));
        graph.addRelationship(relationship("typing", GraphModel.Projection.TYPING,
                "object/homer", "class/Member"));
        graph.addRelationship(relationship("slot", GraphModel.Projection.INSTANCE,
                "object/homer", "slot/homer/name"));

        Set<String> visible = GraphCanvas.initialSchemaNodeKeys(graph);
        assertEquals(Set.of("class/Family", "class/Member"), visible);
        assertEquals(List.of("object/homer"),
                GraphCanvas.hiddenNeighbourKeys(graph, "class/Member", visible));

        visible = new LinkedHashSet<>(visible);
        visible.add("object/homer");
        assertEquals(List.of("slot/homer/name"),
                GraphCanvas.hiddenNeighbourKeys(graph, "object/homer", visible));
    }

    @Test
    void expandsHighDegreeNodesInPagesWithoutMovingTheViewport() throws Exception {
        SwingUtilities.invokeAndWait(() -> {
            GraphCanvas canvas = canvasWithMembers(100);
            Point centre = new Point(400, 250);
            for (int expected : new int[]{33, 65, 97, 101, 101}) {
                click(canvas, centre);
                assertTrue(canvas.getAccessibleContext().getAccessibleDescription()
                        .startsWith(expected + " / 101 nodes | " + (expected - 1) + " edges | "));
                assertTrue(tooltip(canvas, centre).startsWith("Member — Class — "));
            }
            canvas.resetToSchema();
            assertTrue(canvas.getAccessibleContext().getAccessibleDescription().startsWith("1 / 101 nodes | 0 edges | "));
            click(canvas, centre);
            assertTrue(canvas.getAccessibleContext().getAccessibleDescription().startsWith("33 / 101 nodes | 32 edges | "));
        });
    }

    @Test
    void draggingDoesNotExpandAndWheelZoomPreservesTheAnchor() throws Exception {
        SwingUtilities.invokeAndWait(() -> {
            GraphCanvas canvas = canvasWithMembers(1);
            Point centre = new Point(400, 250), target = new Point(550, 330);
            mouse(canvas, MouseEvent.MOUSE_PRESSED, centre);
            mouse(canvas, MouseEvent.MOUSE_DRAGGED, target);
            mouse(canvas, MouseEvent.MOUSE_RELEASED, target);
            assertTrue(canvas.getAccessibleContext().getAccessibleDescription().startsWith("1 / 2 nodes | 0 edges | "));
            assertTrue(tooltip(canvas, target).startsWith("Member — Class — "));
            assertEquals("Click node: show neighbours | Drag: move / pan | Wheel: zoom", tooltip(canvas, centre));
            canvas.dispatchEvent(new MouseWheelEvent(canvas, MouseEvent.MOUSE_WHEEL, 0, 0,
                    target.x, target.y, 0, false, MouseWheelEvent.WHEEL_UNIT_SCROLL, 1, -3));
            assertTrue(tooltip(canvas, target).startsWith("Member — Class — "));
            click(canvas, target);
            assertTrue(canvas.getAccessibleContext().getAccessibleDescription().startsWith("2 / 2 nodes | 1 edges | "));
        });
    }

    private static GraphCanvas canvasWithMembers(int count) {
        GraphModel graph = new GraphModel("FamiliesValidation");
        graph.addNode(node("class/Member", GraphModel.Projection.SCHEMA, List.of("UmlClass")));
        for (int i = 0; i < count; i++) {
            String key = "object/" + i;
            graph.addNode(node(key, GraphModel.Projection.INSTANCE, List.of("Object")));
            graph.addRelationship(relationship("typing/" + i, GraphModel.Projection.TYPING, key, "class/Member"));
        }
        GraphCanvas canvas = new GraphCanvas();
        canvas.setSize(800, 500);
        canvas.setGraph(graph);
        return canvas;
    }

    private static String tooltip(GraphCanvas canvas, Point point) {
        return canvas.getToolTipText(new MouseEvent(canvas, MouseEvent.MOUSE_MOVED, 0, 0,
                point.x, point.y, 0, false));
    }

    private static void click(GraphCanvas canvas, Point point) {
        mouse(canvas, MouseEvent.MOUSE_PRESSED, point);
        mouse(canvas, MouseEvent.MOUSE_RELEASED, point);
    }

    private static void mouse(GraphCanvas canvas, int id, Point point) {
        canvas.dispatchEvent(new MouseEvent(canvas, id, 0, 0, point.x, point.y, 1, false, MouseEvent.BUTTON1));
    }

    private static GraphModel.Node node(String key, GraphModel.Projection projection,
                                        List<String> labels) {
        return new GraphModel.Node(key, "FamiliesValidation", projection,
                "TEST", labels, Map.of("modelKey", "FamiliesValidation"));
    }

    private static GraphModel.Relationship relationship(
            String key, GraphModel.Projection projection, String source, String target) {
        return new GraphModel.Relationship(key, "FamiliesValidation", projection,
                "TEST", source, target, Map.of("modelKey", "FamiliesValidation"));
    }
}
