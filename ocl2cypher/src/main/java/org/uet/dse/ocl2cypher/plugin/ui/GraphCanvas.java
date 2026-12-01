package org.uet.dse.ocl2cypher.plugin.ui;

import javax.swing.*;
import java.awt.*;
import java.awt.event.*;
import java.awt.geom.*;
import java.util.*;
import java.util.List;
import org.uet.dse.ocl2cypher.graph.GraphModel;
import org.uet.dse.ocl2cypher.execution.Neo4jExecutionAdapter;
import static org.uet.dse.ocl2cypher.plugin.ui.WorkbenchStyle.*;

/** Vùng vẽ đồ thị mở rộng dần; chỉ vẽ và bắt chuột trên phần graph đang hiển thị. */
final class GraphCanvas extends JPanel {
    // Bán kính node trong tọa độ graph và số node kề tối đa mở trong một lần bấm.
    private static final int RADIUS = 44, BATCH_SIZE = 32;
    private static final String HELP = "Click node: show neighbours | Drag: move / pan | Wheel: zoom";
    // Tên loại node và màu tương ứng theo cùng chỉ số trong mảng COLORS.
    private static final String[] ROLES = {"Class", "Attribute", "Object", "Value", "Model"};
    private static final Color[] COLORS = {
            new Color(51, 102, 204), new Color(0, 128, 128),
            new Color(204, 102, 0), new Color(128, 64, 160), MUTED
    };

    /** Thông tin trình bày node: nhãn, chỉ số màu và tọa độ tâm trong graph. */
    private static final class Vertex {
        final String title;
        final int role;
        final Point2D.Double position;

        /** Ánh xạ nhãn graph sang loại hiển thị và giữ vị trí tâm node. */
        Vertex(GraphModel.Node node, Point2D.Double position) {
            this.position = position;
            title = Neo4jExecutionAdapter.displayLabel(node);
            role = node.labels().contains("UmlClass") ? 0
                    : node.labels().contains("Attribute") ? 1
                    : node.labels().contains("Object") ? 2
                    : node.labels().contains("AttributeValue") ? 3 : 4;
        }
    }

    /** Hình học cạnh: đường cong, đầu mũi tên, góc và vị trí nhãn. */
    private record Edge(GraphModel.Relationship relationship, Shape path,
                        Point2D.Double tip, double angle, Point2D.Double caption) { }

    // Các node đang hiển thị, tra theo stableKey; không chứa toàn bộ node của mô hình.
    private final Map<String, Vertex> vertices = new LinkedHashMap<>();
    // Cạnh giữa các node đang hiện; routes lưu đường vẽ tính từ vị trí các node.
    private final List<GraphModel.Relationship> visibleEdges = new ArrayList<>();
    private final List<Edge> routes = new ArrayList<>();
    // Mô hình đầy đủ dùng để tìm thêm node kề khi mở rộng graph.
    private GraphModel model;
    // zoom là hệ số phóng; panX/panY là độ dịch bằng pixel so với tâm vùng vẽ.
    private double zoom = 1, panX, panY;
    // Khóa node được chọn, đang kéo và đang nằm dưới con trỏ chuột.
    private String selectedNode, draggedNode, hoveredNode;
    // Kéo một cạnh sẽ di chuyển cả hai node đầu mút của cạnh đó.
    private GraphModel.Relationship draggedEdge;
    // Điểm nhấn ban đầu và điểm chuột gần nhất, đều theo tọa độ màn hình.
    private Point pressOrigin, lastPoint;
    // Phân biệt click/kéo; đánh dấu đường vẽ đã lỗi thời; cờ hiện chú thích màu.
    private boolean dragMoved, routesDirty, legend = true;
    private String status = "";

    /** Khởi tạo nền và các sự kiện chuột: chọn, mở rộng, kéo node/cạnh, di chuyển và zoom. */
    GraphCanvas() {
        setBackground(EDITOR);
        setToolTipText(HELP);
        MouseAdapter mouse = new MouseAdapter() {
            @Override public void mousePressed(MouseEvent event) {
                if (!SwingUtilities.isLeftMouseButton(event)) return;
                pressOrigin = lastPoint = event.getPoint();
                dragMoved = false;
                Point2D.Double world = screenToWorld(lastPoint);
                draggedNode = findNode(world);
                draggedEdge = draggedNode == null ? findEdge(world) : null;
                if (draggedNode != null) selectedNode = draggedNode;
                setCursor(Cursor.getPredefinedCursor(Cursor.MOVE_CURSOR));
                repaint();
            }

            @Override public void mouseDragged(MouseEvent event) {
                if (lastPoint == null) return;
                // Ngưỡng 3 pixel tránh hiểu cú click có rung chuột là thao tác kéo.
                if (!dragMoved && pressOrigin.distance(event.getPoint()) <= 3) return;
                dragMoved = true;
                double dx = event.getX() - lastPoint.x, dy = event.getY() - lastPoint.y;
                // Chia độ dịch pixel cho zoom để chuyển sang độ dịch trong graph.
                if (draggedNode != null) moveNode(draggedNode, dx / zoom, dy / zoom);
                else if (draggedEdge != null) {
                    moveNode(draggedEdge.sourceKey(), dx / zoom, dy / zoom);
                    if (!draggedEdge.sourceKey().equals(draggedEdge.targetKey())) {
                        moveNode(draggedEdge.targetKey(), dx / zoom, dy / zoom);
                    }
                } else {
                    panX += dx;
                    panY += dy;
                }
                lastPoint = event.getPoint();
                repaint();
            }

            @Override public void mouseReleased(MouseEvent event) {
                if (lastPoint == null) return;
                if (!dragMoved && draggedNode != null) expandNode(draggedNode);
                draggedNode = null;
                draggedEdge = null;
                lastPoint = pressOrigin = null;
                mouseMoved(event);
                repaint();
            }

            @Override public void mouseMoved(MouseEvent event) {
                String node = findNode(screenToWorld(event.getPoint()));
                if (!Objects.equals(node, hoveredNode)) {
                    hoveredNode = node;
                    repaint();
                }
                setCursor(Cursor.getPredefinedCursor(node == null
                        ? Cursor.DEFAULT_CURSOR : Cursor.HAND_CURSOR));
            }

            @Override public void mouseExited(MouseEvent event) {
                hoveredNode = null;
                setCursor(Cursor.getDefaultCursor());
                repaint();
            }

            @Override public void mouseWheelMoved(MouseWheelEvent event) {
                zoomAt(event.getPoint(), Math.pow(1.12, -event.getPreciseWheelRotation()));
            }
        };
        addMouseListener(mouse);
        addMouseMotionListener(mouse);
        addMouseWheelListener(mouse);
    }

    /** Thay mô hình graph và đưa vùng vẽ về tổng quan các lớp. */
    void setGraph(GraphModel graph) {
        model = graph;
        resetToSchema();
    }

    /** Xóa phần đã mở rộng, bố trí các node lớp trên lưới rồi căn vừa khung. */
    void resetToSchema() {
        vertices.clear();
        selectedNode = draggedNode = hoveredNode = null;
        draggedEdge = null;
        lastPoint = pressOrigin = null;
        Set<String> keys = initialSchemaNodeKeys(model);
        int columns = Math.max(1, (int) Math.ceil(Math.sqrt(keys.size()))), i = 0;
        for (String key : keys) {
            vertices.put(key, new Vertex(model.node(key),
                    new Point2D.Double(i % columns * 230, i / columns * 190)));
            i++;
        }
        refreshVisibleEdges();
        updateStatus("Click a class to explore attributes and instances");
        fit();
        if (getWidth() <= 1) SwingUtilities.invokeLater(this::fit);
    }

    /** Mở thêm tối đa BATCH_SIZE node kề chưa hiển thị khi người dùng bấm một node. */
    private void expandNode(String key) {
        List<String> neighbours = new ArrayList<>(hiddenNeighbourKeys(model, key, vertices.keySet()));
        // Ưu tiên khai báo schema trước số lượng lớn đối tượng trong snapshot.
        neighbours.sort(Comparator.comparing((String neighbour) ->
                model.node(neighbour).projection() != GraphModel.Projection.SCHEMA).thenComparing(neighbour -> neighbour));
        int count = Math.min(BATCH_SIZE, neighbours.size());
        Point2D.Double centre = vertices.get(key).position;
        for (int i = 0; i < count; i++) {
            String neighbour = neighbours.get(i);
            vertices.put(neighbour, new Vertex(model.node(neighbour), expansionPosition(centre, i)));
        }
        refreshVisibleEdges();
        int remaining = neighbours.size() - count;
        updateStatus(remaining > 0 ? remaining + " more neighbours | Click this node again"
                : count > 0 ? "Neighbours shown | Fit to see the full view" : "All neighbours already shown");
        repaint();
    }

    /** Tìm vị trí quanh node trung tâm theo các vòng, tăng bán kính để tránh chồng node. */
    private Point2D.Double expansionPosition(Point2D.Double centre, int index) {
        double angle = -Math.PI / 2 + Math.PI * 2 * (index % 8) / 8;
        double radius = 230 + index / 8 * 170;
        Point2D.Double candidate = new Point2D.Double();
        boolean overlaps;
        do {
            candidate.setLocation(centre.x + Math.cos(angle) * radius,
                    centre.y + Math.sin(angle) * radius * .8);
            overlaps = vertices.values().stream().anyMatch(vertex ->
                    vertex.position.distance(candidate) < 2 * RADIUS + 60);
            radius += 100;
        } while (overlaps);
        return candidate;
    }

    /** Chỉ giữ cạnh có cả hai đầu đang hiển thị và đánh dấu cần tính lại đường vẽ. */
    private void refreshVisibleEdges() {
        visibleEdges.clear();
        if (model != null) for (GraphModel.Relationship edge : model.relationships()) {
            if (vertices.containsKey(edge.sourceKey()) && vertices.containsKey(edge.targetKey())) visibleEdges.add(edge);
        }
        routesDirty = true;
    }

    /** Cập nhật số node/cạnh hiển thị và mô tả hỗ trợ khả năng truy cập. */
    private void updateStatus(String message) {
        status = vertices.size() + " / " + (model == null ? 0 : model.nodes().size())
                + " nodes | " + visibleEdges.size() + " edges | " + message;
        getAccessibleContext().setAccessibleDescription(status);
    }

    /** Phóng to hoặc thu nhỏ quanh tâm vùng vẽ theo hệ số truyền vào. */
    void zoomBy(double factor) {
        zoomAt(new Point(getWidth() / 2, getHeight() / 2), factor);
    }

    /** Đổi mức zoom nhưng giữ điểm graph dưới vị trí chuột không bị xê dịch trên màn hình. */
    private void zoomAt(Point anchor, double factor) {
        Point2D.Double world = screenToWorld(anchor);
        zoom = Math.max(.08, Math.min(3, zoom * factor));
        panX = anchor.x - getWidth() / 2.0 - world.x * zoom;
        panY = anchor.y - getHeight() / 2.0 - world.y * zoom;
        repaint();
    }

    /** Tính khung bao node/cạnh và điều chỉnh zoom, độ dịch để đồ thị vừa vùng xem. */
    void fit() {
        Rectangle2D bounds = null;
        for (Vertex vertex : vertices.values()) {
            Rectangle2D card = cardBounds(vertex.position);
            if (bounds == null) bounds = card;
            else bounds.add(card);
        }
        refreshRoutes();
        for (Edge edge : routes) bounds.add(edge.path().getBounds2D());
        if (bounds == null || getWidth() <= 1 || getHeight() <= 1) {
            zoom = 1;
            panX = panY = 0;
        } else {
            zoom = Math.max(.08, Math.min(1.2, Math.min((getWidth() - 100.0) / bounds.getWidth(),
                    (getHeight() - 140.0) / bounds.getHeight())));
            panX = -bounds.getCenterX() * zoom;
            panY = -bounds.getCenterY() * zoom;
        }
        repaint();
    }

    /** Bật hoặc tắt bảng chú thích màu của các loại node. */
    void toggleLegend() {
        legend = !legend;
        repaint();
    }

    /** Hiển thị nhãn và loại node/cạnh dưới chuột, hoặc hướng dẫn thao tác chung. */
    @Override public String getToolTipText(MouseEvent event) {
        Point2D.Double world = screenToWorld(event.getPoint());
        String key = findNode(world);
        if (key != null) {
            Vertex vertex = vertices.get(key);
            return vertex.title + " \u2014 " + ROLES[vertex.role] + " \u2014 " + key;
        }
        GraphModel.Relationship edge = findEdge(world);
        return edge == null ? HELP : edge.physicalType() + ": " + edge.sourceKey() + " -> " + edge.targetKey();
    }

    /** Vẽ graph trong hệ tọa độ đã zoom/dịch, rồi vẽ chú thích bằng tọa độ màn hình. */
    @Override protected void paintComponent(Graphics graphics) {
        super.paintComponent(graphics);
        Graphics2D g = (Graphics2D) graphics.create();
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING, RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
        if (vertices.isEmpty()) {
            g.setColor(MUTED);
            String hint = model == null ? "Load a USE/SOIL snapshot to explore the graph" : "No classes to display";
            g.drawString(hint, Math.max(12, (getWidth() - g.getFontMetrics().stringWidth(hint)) / 2), getHeight() / 2);
        } else {
            AffineTransform screen = g.getTransform();
            g.translate(getWidth() / 2.0 + panX, getHeight() / 2.0 + panY);
            g.scale(zoom, zoom);
            paintEdges(g);
            paintNodes(g);
            g.setTransform(screen);
            paintOverlay(g);
        }
        g.dispose();
    }

    /** Vẽ node hình tròn, nhãn và vùng nhấn mạnh cho node được chọn hoặc rê chuột tới. */
    private void paintNodes(Graphics2D g) {
        for (Map.Entry<String, Vertex> entry : vertices.entrySet()) {
            Vertex vertex = entry.getValue();
            Rectangle2D bounds = cardBounds(vertex.position);
            if (!g.getClipBounds().intersects(bounds)) continue;
            float x = (float) bounds.getX(), y = (float) bounds.getY();
            boolean active = entry.getKey().equals(selectedNode) || entry.getKey().equals(hoveredNode);
            Color color = COLORS[vertex.role];
            Shape circle = new Ellipse2D.Double(x, y, 2 * RADIUS, 2 * RADIUS);
            if (active) {
                g.setColor(SELECTION);
                g.fill(new Ellipse2D.Double(x - 5, y - 5, 2 * RADIUS + 10, 2 * RADIUS + 10));
            }
            g.setColor(tint(color));
            g.fill(circle);
            g.setColor(color);
            g.setStroke(new BasicStroke((float) ((active ? 2.4 : 1.6) / zoom)));
            g.draw(circle);
            g.setColor(TEXT);
            g.setFont(getFont().deriveFont(Font.BOLD, 11f));
            String caption = elide(g, vertex.title, 2 * RADIUS - 8);
            FontMetrics metrics = g.getFontMetrics();
            g.drawString(caption, (float) (vertex.position.x - metrics.stringWidth(caption) / 2.0),
                    (float) (vertex.position.y + metrics.getAscent() / 2.0 - 1));
        }
    }

    /** Vẽ đường nối, mũi tên và nhãn cạnh; ẩn bớt nhãn khi thu nhỏ hoặc có nhiều cạnh. */
    private void paintEdges(Graphics2D g) {
        refreshRoutes();
        for (Edge edge : routes) {
            boolean active = edge.relationship() == draggedEdge;
            g.setColor(active ? ACCENT : MUTED);
            g.setStroke(new BasicStroke((float) ((active ? 2 : 1.2) / zoom)));
            g.draw(edge.path());
            Point2D.Double tip = edge.tip();
            double angle = edge.angle();
            Path2D arrow = new Path2D.Double();
            arrow.moveTo(tip.x, tip.y);
            arrow.lineTo(tip.x - Math.cos(angle - .45) * 9, tip.y - Math.sin(angle - .45) * 9);
            arrow.lineTo(tip.x - Math.cos(angle + .45) * 9, tip.y - Math.sin(angle + .45) * 9);
            arrow.closePath();
            g.fill(arrow);
            if (zoom < .65 || (routes.size() > 24 && !active)) continue;
            g.setFont(getFont().deriveFont(10f));
            String label = elide(g, edge.relationship().properties().getOrDefault("targetRole", edge.relationship().physicalType()), 130);
            int width = g.getFontMetrics().stringWidth(label);
            float x = (float) edge.caption().x - width / 2f, y = (float) edge.caption().y;
            g.setColor(EDITOR);
            g.fillRoundRect((int) x - 4, (int) y - 11, width + 8, 16, 5, 5);
            g.setColor(MUTED);
            g.drawString(label, x, y);
        }
    }

    /** Tính lại đường cong khi node di chuyển hoặc tập hiển thị thay đổi; tách các cạnh song song. */
    private void refreshRoutes() {
        if (!routesDirty) return;
        routes.clear();
        Map<List<String>, List<GraphModel.Relationship>> groups = new LinkedHashMap<>();
        for (GraphModel.Relationship edge : visibleEdges) {
            List<String> pair = edge.sourceKey().compareTo(edge.targetKey()) <= 0
                    ? List.of(edge.sourceKey(), edge.targetKey()) : List.of(edge.targetKey(), edge.sourceKey());
            groups.computeIfAbsent(pair, unused -> new ArrayList<>()).add(edge);
        }
        for (List<GraphModel.Relationship> group : groups.values()) for (int i = 0; i < group.size(); i++) {
            GraphModel.Relationship edge = group.get(i);
            Point2D.Double source = vertices.get(edge.sourceKey()).position, target = vertices.get(edge.targetKey()).position;
            Point2D.Double control, start, tip, caption;
            Shape path;
            // Cạnh tự nối dùng đường cong vòng; cạnh giữa hai node được uốn lệch nhau.
            if (source == target) {
                start = new Point2D.Double(source.x - RADIUS * .7, source.y + RADIUS * .7);
                tip = new Point2D.Double(start.x, source.y - RADIUS * .7);
                double left = start.x - 100 - i * 36;
                path = new CubicCurve2D.Double(start.x, start.y, left, start.y + 60, left, tip.y - 60, tip.x, tip.y);
                control = new Point2D.Double(left, tip.y - 60);
                caption = new Point2D.Double(start.x + .75 * (left - start.x), source.y - 4);
            } else {
                double dx = target.x - source.x, dy = target.y - source.y, length = Math.hypot(dx, dy);
                double bend = (i - (group.size() - 1) / 2.0) * 65;
                if (edge.sourceKey().compareTo(edge.targetKey()) > 0) bend = -bend;
                control = new Point2D.Double((source.x + target.x) / 2 - dy / Math.max(1, length) * bend,
                        (source.y + target.y) / 2 + dx / Math.max(1, length) * bend);
                start = boundary(source, control);
                tip = boundary(target, control);
                path = new QuadCurve2D.Double(start.x, start.y, control.x, control.y, tip.x, tip.y);
                caption = new Point2D.Double((start.x + 2 * control.x + tip.x) / 4, (start.y + 2 * control.y + tip.y) / 4 - 4);
            }
            routes.add(new Edge(edge, path, tip, Math.atan2(tip.y - control.y, tip.x - control.x), caption));
        }
        routesDirty = false;
    }

    /** Vẽ chú thích màu, trạng thái và hướng dẫn cố định trên màn hình, không chịu phép zoom. */
    private void paintOverlay(Graphics2D g) {
        g.setFont(getFont().deriveFont(11f));
        if (legend) {
            g.setColor(MUTED);
            g.drawString("CLASS OVERVIEW / NEIGHBOURHOOD", 16, 23);
            int x = 16;
            for (int i = 0; i < ROLES.length; i++) {
                g.setColor(COLORS[i]);
                g.fillOval(x, 35, 6, 6);
                g.drawString(ROLES[i], x + 11, 41);
                x += g.getFontMetrics().stringWidth(ROLES[i]) + 27;
            }
        }
        g.setColor(EDITOR);
        g.fillRect(0, getHeight() - 45, getWidth(), 45);
        g.setColor(MUTED);
        g.drawString(elide(g, status, getWidth() - 24), 12, getHeight() - 27);
        g.drawString(elide(g, HELP, getWidth() - 24), 12, getHeight() - 10);
    }

    /** Pha màu node với màu trắng để nhãn chữ đen vẫn dễ đọc. */
    private static Color tint(Color c) {
        return new Color(255 - (255 - c.getRed()) / 4, 255 - (255 - c.getGreen()) / 4, 255 - (255 - c.getBlue()) / 4);
    }

    /** Rút gọn nhãn bằng dấu ba chấm nếu chiều rộng văn bản vượt không gian cho phép. */
    private static String elide(Graphics2D g, String text, int width) {
        if (g.getFontMetrics().stringWidth(text) <= width) return text;
        int end = text.length();
        while (end > 0 && g.getFontMetrics().stringWidth(text.substring(0, end) + "\u2026") > width) end--;
        return text.substring(0, end) + "\u2026";
    }

    /** Trả hình chữ nhật bao node có tâm tại vị trí trong hệ tọa độ graph. */
    private static Rectangle2D cardBounds(Point2D point) {
        return new Rectangle2D.Double(point.getX() - RADIUS, point.getY() - RADIUS, 2 * RADIUS, 2 * RADIUS);
    }

    /** Tìm điểm trên chu vi node theo hướng cho trước để đường nối không xuyên tâm node. */
    private static Point2D.Double boundary(Point2D.Double centre, Point2D.Double toward) {
        double dx = toward.x - centre.x, dy = toward.y - centre.y;
        double length = Math.max(1e-6, Math.hypot(dx, dy));
        return new Point2D.Double(centre.x + dx / length * RADIUS, centre.y + dy / length * RADIUS);
    }

    /** Đổi tọa độ chuột trên màn hình sang tọa độ graph bằng cách đảo phép dịch và zoom. */
    private Point2D.Double screenToWorld(Point point) {
        return new Point2D.Double((point.x - getWidth() / 2.0 - panX) / zoom, (point.y - getHeight() / 2.0 - panY) / zoom);
    }

    /** Tìm khóa node chứa điểm trong hệ tọa độ graph, trả null nếu không trúng node. */
    private String findNode(Point2D point) {
        for (Map.Entry<String, Vertex> entry : vertices.entrySet()) {
            if (entry.getValue().position.distance(point) <= RADIUS) return entry.getKey();
        }
        return null;
    }

    /** Tìm cạnh gần điểm chuột, với vùng bắt chuột có độ rộng quy đổi theo mức zoom. */
    private GraphModel.Relationship findEdge(Point2D point) {
        refreshRoutes();
        for (Edge edge : routes) {
            if (new BasicStroke((float) (10 / zoom)).createStrokedShape(edge.path()).contains(point)) return edge.relationship();
        }
        return null;
    }

    /** Dịch vị trí node trong hệ tọa độ graph và yêu cầu tính lại đường nối. */
    private void moveNode(String key, double dx, double dy) {
        Point2D.Double position = vertices.get(key).position;
        position.setLocation(position.x + dx, position.y + dy);
        routesDirty = true;
    }

    /** Lấy khóa các node lớp thuộc schema, sắp xếp ổn định cho tổng quan ban đầu. */
    static Set<String> initialSchemaNodeKeys(GraphModel model) {
        Set<String> keys = new LinkedHashSet<>();
        if (model != null) model.nodes().stream()
                .filter(node -> node.projection() == GraphModel.Projection.SCHEMA && node.labels().contains("UmlClass"))
                .map(GraphModel.Node::stableKey).sorted().forEach(keys::add);
        return keys;
    }

    /** Lấy các node kề theo cả hai chiều, loại node đang hiển thị và loại trùng. */
    static List<String> hiddenNeighbourKeys(GraphModel model, String nodeKey, Set<String> visibleNodeKeys) {
        if (model == null || nodeKey == null || visibleNodeKeys == null) return List.of();
        Set<String> neighbours = new TreeSet<>();
        for (GraphModel.Relationship edge : model.relationships()) {
            if (edge.sourceKey().equals(nodeKey)) neighbours.add(edge.targetKey());
            if (edge.targetKey().equals(nodeKey)) neighbours.add(edge.sourceKey());
        }
        neighbours.removeAll(visibleNodeKeys);
        return List.copyOf(neighbours);
    }
}
