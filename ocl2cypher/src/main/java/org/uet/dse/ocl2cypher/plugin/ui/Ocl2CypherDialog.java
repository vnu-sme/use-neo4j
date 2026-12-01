package org.uet.dse.ocl2cypher.plugin.ui;

import static org.uet.dse.ocl2cypher.plugin.ui.WorkbenchStyle.*;

import org.neo4j.driver.*;
import org.tzi.use.gui.main.MainWindow;
import static org.uet.dse.ocl2cypher.cypher.CypherAst.Dialect.CYPHER_5;
import org.uet.dse.ocl2cypher.cypher.Serializer;
import org.uet.dse.ocl2cypher.diagnostics.Result;
import org.uet.dse.ocl2cypher.execution.Neo4jExecutionAdapter;
import org.uet.dse.ocl2cypher.execution.Neo4jBrowserScript;
import org.uet.dse.ocl2cypher.execution.UseEvaluationAdapter;
import org.uet.dse.ocl2cypher.graph.GraphModel;
import org.uet.dse.ocl2cypher.input.*;

import javax.swing.*;
import javax.swing.event.DocumentEvent;
import javax.swing.event.DocumentListener;
import javax.swing.filechooser.FileNameExtensionFilter;
import javax.swing.table.DefaultTableModel;
import javax.swing.table.TableRowSorter;
import java.awt.*;
import java.awt.datatransfer.StringSelection;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.*;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicReference;
import java.util.function.Consumer;

/**
 * Cửa sổ Swing ba cột: kết nối Neo4j, nạp dữ liệu, dịch OCL và đối chiếu kết
 * quả với USE.
 */
// JFrame cung cấp cửa sổ độc lập với các nút thu nhỏ/phóng to của hệ điều hành.
// Tên lớp vẫn giữ hậu tố Dialog để tương thích với nơi mở plugin.
public class Ocl2CypherDialog extends JFrame {

    // Các trường kết nối được đọc khi người dùng bấm Connect.
    private final JTextField uri = field(Neo4jExecutionAdapter.DEFAULT_URI);
    private final JTextField database = field(Neo4jExecutionAdapter.DEFAULT_DATABASE);
    private final JTextField user = field(Neo4jExecutionAdapter.DEFAULT_USER);
    private final JPasswordField password = passwordField();
    private final JLabel connectionStatus = smallLabel("Not connected");
    private final JButton connect = button("1. Connect", true);
    // Đường dẫn đầu vào; oclPath để trống nếu invariant đã có trong file USE.
    private final JTextField usePath = field("");
    private final JTextField soilPath = field("");
    private final JTextField oclPath = field("");
    // Tên invariant đang chọn; invariantRows chứa các nút radio tương ứng.
    private String selectedInvariant = "";
    private final JPanel invariantRows = panel(new GridBagLayout(), SURFACE);

    // Các bước xử lý: kết nối → nạp graph → sinh Cypher → thực thi.
    private final JButton load = button("2. Load Graph", true);
    private final JButton translate = button("3. Generate Cypher", true);
    private final JButton execute = button("4. Execute Query", true);
    private final JButton copyCypher = button("Copy Cypher", false);
    private final JButton exportCypher = button("Export Cypher\u2026", false);
    private final JButton exportResult = button("Export Result\u2026", false);

    // Các vùng văn bản cho truy vấn, báo cáo đầy đủ và thông báo tiến trình.
    private final JTextArea cypher = area(true, new Color(0, 0, 128));
    private final JTextArea resultText = area(false, TEXT);
    private final JTextArea statusText = area(false, TEXT);
    private final JLabel footerStatus = smallLabel("Ready");
    private final JLabel clock = smallLabel("");
    private final GraphCanvas graph = new GraphCanvas();

    // Dữ liệu bảng vi phạm; sorter hỗ trợ sắp xếp và lọc mà không đổi dữ liệu gốc.
    private final DefaultTableModel resultModel = new DefaultTableModel(
            new Object[]{"#", "USE ID", "Result"}, 0) {
        @Override
        public boolean isCellEditable(int row, int column) {
            return false;
        }
    };
    private final JTable resultTable = new JTable(resultModel);
    private final TableRowSorter<DefaultTableModel> resultSorter = new TableRowSorter<>(resultModel);

    // Driver và database hiện dùng; AtomicReference hỗ trợ chia sẻ trạng thái với tác vụ nền.
    private final AtomicReference<ConnectedDriver> driverRef = new AtomicReference<>();
    // Bộ file đã đọc cùng graph chuẩn bị sẵn để biên dịch và thực thi.
    private final AtomicReference<LoadPreparation> inputRef = new AtomicReference<>();
    // Bộ nhớ đệm kết quả biên dịch invariant và truy vấn kèm tham số.
    private final AtomicReference<FileCompilation> compilationRef = new AtomicReference<>();
    // Cặp kết nối/graph đã nạp thành công, tránh thực thi trên dữ liệu chưa được nạp.
    private final AtomicReference<MaterializedGraph> materializedRef = new AtomicReference<>();
    // Tái sử dụng đánh giá USE cho cùng bộ đầu vào khi kiểm tra nhiều invariant.
    private final AtomicReference<UseEvaluationAdapter.Result> useEvaluationRef = new AtomicReference<>();
    // Ngăn tác vụ nạp graph và thực thi truy vấn chạy chồng lên nhau.
    private final AtomicBoolean queryRunning = new AtomicBoolean();
    // Đặt khi cửa sổ đóng (chỉ đọc/ghi trên EDT); kết nối hoàn tất sau đó sẽ bị đóng ngay.
    private boolean disposed;
    // Đồng hồ ở thanh trạng thái; dừng khi đóng cửa sổ để không giữ tham chiếu tới dialog.
    private final javax.swing.Timer clockTimer = new javax.swing.Timer(1000, e -> clock.setText(
            LocalTime.now().format(DateTimeFormatter.ofPattern("HH:mm"))));

    /**
     * Tạo cửa sổ công cụ gắn với USE; tham số Session hiện chưa được sử dụng.
     */
    // public Ocl2CypherDialog(MainWindow parent, org.tzi.use.main.Session ignored) {
    //     super(parent, "OCL2Cypher", false);
    //     initUi();
    // }
    public Ocl2CypherDialog(MainWindow parent, org.tzi.use.main.Session ignored) {
        super("OCL2Cypher");
        initUi();
        setLocationRelativeTo(parent);
    }

    /**
     * Thiết lập kích thước, bố cục, sự kiện các nút và trạng thái ban đầu.
     */
    private void initUi() {
        // Đóng riêng cửa sổ plugin và giải phóng tài nguyên; không thoát toàn bộ USE.
        setDefaultCloseOperation(DISPOSE_ON_CLOSE);
        getContentPane().setBackground(WINDOW);
        // Bố cục ngoài: NORTH là thanh công cụ, CENTER là ba cột, SOUTH là thanh trạng thái.
        // CENTER nhận không gian còn lại khi cửa sổ thay đổi kích thước.
        setLayout(new BorderLayout());
        setSize(1280, 760);
        setMinimumSize(new Dimension(1024, 620));
        add(topBar(), BorderLayout.NORTH);
        add(workspace(), BorderLayout.CENTER);
        add(footer(), BorderLayout.SOUTH);
        // ActionListener chạy khi bấm nút; e -> ... là hàm xử lý sự kiện viết bằng lambda.
        connect.addActionListener(e -> toggleConnection());
        load.addActionListener(e -> loadFiles());
        translate.addActionListener(e -> compileSelected());
        execute.addActionListener(e -> executeQuery());
        copyCypher.addActionListener(e -> copyDesktopCypher());
        copyCypher.setToolTipText("Copy a self-contained query for Neo4j Desktop/Browser");
        exportCypher.addActionListener(e -> exportDesktopCypher());
        exportCypher.setToolTipText("Save the generated Cypher query to a file");
        exportResult.addActionListener(e -> export(resultText.getText(), "result.txt", "txt"));
        exportResult.setToolTipText("Save the USE / Neo4j comparison report to a file");
        translate.setEnabled(false);
        execute.setEnabled(false);
        load.setEnabled(false);
        status("OCL2Cypher is ready. Connect to Neo4j, then load a USE/SOIL snapshot.");
        clockTimer.start();
        // setLocationRelativeTo(getParent());
    }

    /**
     * Tạo thanh công cụ: các bước xử lý bên trái, sao chép và xuất kết quả bên
     * phải.
     */
    private JComponent topBar() {
        JPanel bar = panel(new BorderLayout(10, 0), WINDOW);
        bar.setBorder(BorderFactory.createCompoundBorder(
                BorderFactory.createMatteBorder(0, 0, 1, 0, BORDER), BorderFactory.createEmptyBorder(2, 4, 2, 4)));
        // FlowLayout xếp nút theo thứ tự add; căn trái, cách ngang 6 và cách dọc 4 pixel.
        JPanel workflow = panel(new FlowLayout(FlowLayout.LEFT, 6, 4), WINDOW);
        workflow.add(connect);
        workflow.add(load);
        workflow.add(translate);
        workflow.add(execute);
        JPanel outputs = panel(new FlowLayout(FlowLayout.RIGHT, 6, 4), WINDOW);
        outputs.add(copyCypher);
        outputs.add(exportCypher);
        outputs.add(exportResult);
        bar.add(workflow, BorderLayout.WEST);
        bar.add(outputs, BorderLayout.EAST);
        return bar;
    }

    /**
     * Chia vùng làm việc thành ba cột có thanh phân cách kéo được.
     */
    private JComponent workspace() {
        // HORIZONTAL_SPLIT đặt hai thành phần cạnh nhau theo chiều trái–phải.
        // Ghép cột giữa với cột phải trước, rồi đặt cả nhóm bên phải cột trái.
        // Tham số cuối của split là resizeWeight: phân bổ phần chiều rộng tăng/giảm,
        // khác với tỷ lệ vị trí thanh phân cách ban đầu đặt trong setDividerLocation.
        JSplitPane centerRight = split(JSplitPane.HORIZONTAL_SPLIT, centerColumn(), rightColumn(), .66);
        JSplitPane all = split(JSplitPane.HORIZONTAL_SPLIT, leftColumn(), centerRight, .315);
        // Đặt tỷ lệ chia sau khi Swing đã bố trí các khung con.
        SwingUtilities.invokeLater(() -> {
            // Cột trái chiếm khoảng 31,5% chiều rộng khả dụng; nhóm giữa–phải nhận phần còn lại.
            all.setDividerLocation(.315);
            // Cột giữa chiếm khoảng 66% của nhóm giữa–phải, không phải 66% toàn cửa sổ.
            centerRight.setDividerLocation(.66);
        });
        return all;
    }

    /**
     * Xếp khung kết nối, chọn file và danh sách invariant theo chiều dọc.
     */
    private JComponent leftColumn() {
        JPanel p = panel(new GridBagLayout(), WINDOW);
        p.setBorder(BorderFactory.createEmptyBorder(7, 5, 7, 4));
        // gridx/gridy là cột/hàng (từ 0); weight quy định phân bổ phần không gian dư.
        GridBagConstraints g = new GridBagConstraints();
        // Ràng buộc dưới đây áp dụng cho connectionCard khi add vào panel p.
        // Cột 0, hàng 0 là ô đầu tiên; không phải tọa độ pixel (x, y).
        g.gridx = 0;
        // Giãn thành phần đầy cả chiều ngang và chiều dọc của ô được cấp.
        g.fill = GridBagConstraints.BOTH;
        // weightx=1 cho cột nhận chiều ngang dư; không có nghĩa rộng 1 pixel hoặc luôn chiếm 100%.
        g.weightx = 1;
        // Khoảng cách ngoài thành phần theo thứ tự: trên, trái, dưới, phải (pixel).
        g.insets = new Insets(0, 0, 7, 0);
        g.gridy = 0;
        p.add(connectionCard(), g);
        // Dùng lại g cho hàng tiếp theo; GridBagLayout lưu bản sao ràng buộc ở mỗi lần add.
        g.gridy = 1;
        p.add(filesCard(), g);
        // Danh sách invariant nhận phần chiều cao dư khi cửa sổ được kéo lớn.
        g.gridy = 2;
        g.weighty = 1;
        g.insets = new Insets(0, 0, 0, 0);
        p.add(invariantsCard(), g);
        return p;
    }

    /**
     * Tạo các ô thông tin kết nối Neo4j và nhãn báo trạng thái.
     */
    private JComponent connectionCard() {
        JPanel content = panel(new GridBagLayout(), SURFACE);
        GridBagConstraints g = formGbc();
        addRow(content, g, 0, "URI", uri, null);
        // Một hàng, ba cột bằng nhau cho Database/User/Password, cách ngang 7 pixel.
        JPanel credentials = panel(new GridLayout(1, 3, 7, 0), SURFACE);
        credentials.add(labelled("Database", database));
        credentials.add(labelled("User", user));
        credentials.add(labelled("Password", password));
        g.gridx = 0;
        g.gridy = 1;
        // Nhóm thông tin đăng nhập chiếm cả ba cột của biểu mẫu ngoài.
        g.gridwidth = 3;
        g.weightx = 1;
        content.add(credentials, g);
        g.gridy = 2;
        g.insets = new Insets(6, 0, 0, 0);
        content.add(connectionStatus, g);
        return card("Neo4j Connection", null, content);
    }

    /**
     * Tạo các hàng chọn file USE, SOIL và file OCL bổ sung tùy chọn.
     */
    private JComponent filesCard() {
        JPanel content = panel(new GridBagLayout(), SURFACE);
        GridBagConstraints g = formGbc();
        addRow(content, g, 0, "USE File", usePath, browse(usePath, "use"));
        addRow(content, g, 1, "SOIL File", soilPath, browse(soilPath, "soil"));
        addRow(content, g, 2, "OCL File", oclPath, browse(oclPath, "ocl"));
        oclPath.setToolTipText("Optional: extra invariants in a separate .ocl file");
        return card("Input Files", null, content);
    }

    /**
     * Bọc danh sách invariant trong vùng cuộn để hiển thị khi có nhiều ràng
     * buộc.
     */
    private JComponent invariantsCard() {
        invariantRows.setBackground(EDITOR);
        JScrollPane rows = scroll(invariantRows);
        return card("Invariants", null, rows);
    }

    /**
     * Chia cột giữa thành vùng xem đồ thị phía trên và trình soạn Cypher phía
     * dưới.
     */
    private JComponent centerColumn() {
        // VERTICAL_SPLIT đặt Graph phía trên, Cypher phía dưới; vị trí ban đầu khoảng 56% ở trên.
        JSplitPane p = split(JSplitPane.VERTICAL_SPLIT, graphCard(), cypherCard(), .56);
        p.setBorder(BorderFactory.createEmptyBorder(7, 0, 7, 0));
        SwingUtilities.invokeLater(() -> p.setDividerLocation(.56));
        return p;
    }

    /**
     * Tạo khung đồ thị cùng các nút xem schema, zoom, căn vừa và bật/tắt chú
     * thích.
     */
    private JComponent graphCard() {
        // Thanh nút trên tiêu đề Graph: căn phải, cách ngang 4 pixel, không thêm khoảng dọc.
        JPanel tools = panel(new FlowLayout(FlowLayout.RIGHT, 4, 0), SURFACE);
        JButton schema = button("Schema", false);
        schema.setToolTipText("Return to the class overview");
        JButton plus = small("+", "Zoom in"), minus = small("\u2212", "Zoom out"),
                fit = small("Fit", "Fit the graph to the view"), legend = small("Legend", "Show / hide the legend");
        // Gắn hành vi của từng nút với các thao tác trên GraphCanvas.
        schema.addActionListener(e -> graph.resetToSchema());
        // Nhân mức zoom với 1,18 khi phóng; chia cho 1,18 khi thu. Chỉ đổi graph, không đổi cửa sổ.
        plus.addActionListener(e -> graph.zoomBy(1.18));
        minus.addActionListener(e -> graph.zoomBy(1 / 1.18));
        fit.addActionListener(e -> graph.fit());
        legend.addActionListener(e -> graph.toggleLegend());
        tools.add(schema);
        tools.add(plus);
        tools.add(minus);
        tools.add(fit);
        tools.add(legend);
        return card("Graph View", tools, graph);
    }

    /**
     * Tạo vùng hiển thị Cypher có thanh cuộn và cột số dòng.
     */
    private JComponent cypherCard() {
        JScrollPane editor = scroll(cypher);
        // Đặt số dòng trong row header để cuộn dọc đồng bộ với nội dung Cypher.
        editor.setRowHeaderView(new LineNumbers(cypher));
        return card("Cypher Editor", null, editor);
    }

    /**
     * Chia cột phải thành kết quả truy vấn và thông báo trạng thái.
     */
    private JComponent rightColumn() {
        // Chia cột phải theo chiều trên–dưới: Result khoảng 66%, Status nhận phần còn lại.
        JSplitPane p = split(JSplitPane.VERTICAL_SPLIT, resultCard(), card("Status", null, scroll(statusText)), .66);
        p.setBorder(BorderFactory.createEmptyBorder(7, 5, 7, 5));
        SwingUtilities.invokeLater(() -> p.setDividerLocation(.66));
        return p;
    }

    /**
     * Tạo bảng đối tượng vi phạm có bộ lọc và tab báo cáo dạng văn bản.
     */
    private JComponent resultCard() {
        styleTable(resultTable);
        resultTable.setRowSorter(resultSorter);
        JTextField filter = field("");
        // Lắng nghe thay đổi nội dung ô nhập để lọc ngay khi gõ, xóa hoặc dán văn bản.
        filter.getDocument().addDocumentListener(new DocumentListener() {
            public void insertUpdate(DocumentEvent e) {
                filter(filter.getText());
            }

            public void removeUpdate(DocumentEvent e) {
                filter(filter.getText());
            }

            public void changedUpdate(DocumentEvent e) {
                filter(filter.getText());
            }
        });
        JPanel filterBar = panel(new BorderLayout(6, 0), SURFACE);
        filterBar.setBorder(BorderFactory.createEmptyBorder(0, 0, 5, 0));
        filterBar.add(smallLabel("Filter"), BorderLayout.WEST);
        filterBar.add(filter, BorderLayout.CENTER);
        JPanel table = panel(new BorderLayout(), SURFACE);
        table.add(filterBar, BorderLayout.NORTH);
        table.add(scroll(resultTable));
        JTabbedPane tabs = new JTabbedPane();
        tabs.setBackground(SURFACE);
        tabs.setForeground(TEXT);
        tabs.addTab("Query Results", table);
        tabs.addTab("Text / JSON", scroll(resultText));
        return card("Result", null, tabs);
    }

    /**
     * Tạo thanh trạng thái phía dưới cùng với đồng hồ.
     */
    private JComponent footer() {
        JPanel p = panel(new BorderLayout(), SURFACE_2);
        // Kích thước mong muốn, không phải bắt buộc; BorderLayout thường giữ cao 27 và giãn chiều rộng.
        p.setPreferredSize(new Dimension(100, 27));
        p.setBorder(BorderFactory.createCompoundBorder(BorderFactory.createMatteBorder(1, 0, 0, 0, BORDER), BorderFactory.createEmptyBorder(4, 8, 4, 8)));
        JPanel state = panel(new BorderLayout(5, 0), SURFACE_2);
        JLabel dot = new JLabel("●");
        dot.setForeground(OK);
        state.add(dot, BorderLayout.WEST);
        state.add(footerStatus, BorderLayout.CENTER);
        p.add(state, BorderLayout.CENTER);
        p.add(clock, BorderLayout.EAST);
        return p;
    }

    /**
     * Chuyển giữa kết nối và ngắt kết nối khi không có tác vụ đang chạy.
     */
    private void toggleConnection() {
        if (queryRunning.get()) {
            status("A query is still running. Wait before changing the connection.");
            return;
        }
        if (driverRef.get() == null) {
            connect();
        } else {
            disconnect();
        }
    }

    /**
     * Kiểm tra thông tin đăng nhập, rồi kết nối Neo4j ở luồng nền để giao diện
     * không bị treo.
     */
    private void connect() {
        String u = uri.getText().trim(), db = database.getText().trim(), usr = user.getText().trim();
        if (u.isEmpty() || db.isEmpty() || usr.isEmpty()) {
            warn("URI, database and user are required.");
            return;
        }
        String pass = new String(password.getPassword());
        connect.setEnabled(false);
        busy(true);
        status("Connecting to " + u + " / " + db + " …");
        // runInBackground nhận bốn phần: công việc nền, callback thành công, callback lỗi,
        // và callback dọn trạng thái luôn chạy. Các callback giao diện được thực thi trên EDT.
        runInBackground(() -> {
            Driver driver = GraphDatabase.driver(u, AuthTokens.basic(usr, pass));
            try {
                driver.verifyConnectivity();
                try (Session s = driver.session(SessionConfig.forDatabase(db))) {
                    s.run("RETURN 1").consume();
                }
            } catch (RuntimeException failure) {
                driver.close();
                throw failure;
            }
            return new ConnectedDriver(driver, db);
        }, connected -> {
            // Nếu đóng cửa sổ trong lúc đang kết nối, đóng driver vừa tạo để tránh rò rỉ tài nguyên.
            if (disposed) {
                connected.driver().close();
                return;
            }
            driverRef.set(connected);
            materializedRef.set(null);
            connect.setText("Disconnect");
            connectionStatus.setText("Connected: " + db);
            connectionStatus.setForeground(OK);
            load.setEnabled(true);
            execute.setEnabled(false);
            status("Connection established. Load the USE/SOIL snapshot into Neo4j next.");
        }, failure -> {
            connectionStatus.setText("Failed to connect");
            connectionStatus.setForeground(ERROR_COLOR);
            status("Connection failed: " + message(failure));
        }, () -> {
            connect.setEnabled(true);
            busy(false);
        });
    }

    /**
     * Đóng driver và hủy xác nhận đồ thị đã nạp cho kết nối cũ.
     */
    private void disconnect() {
        // Lấy kết nối cũ và xóa tham chiếu trong một thao tác nguyên tử, rồi đóng kết nối cũ.
        ConnectedDriver c = driverRef.getAndSet(null);
        if (c != null) {
            c.driver().close();
        }
        materializedRef.set(null);
        connect.setText("1. Connect");
        connectionStatus.setText("Not connected");
        connectionStatus.setForeground(ERROR_COLOR);
        load.setEnabled(false);
        execute.setEnabled(false);
        status("Disconnected from Neo4j. Reconnect and load the snapshot before executing Cypher.");
    }

    /**
     * Đọc và biên dịch USE/SOIL/OCL ở luồng nền, sau đó chuyển sang bước ghi
     * graph.
     */
    private void loadFiles() {
        ConnectedDriver connection = driverRef.get();
        if (connection == null) {
            warn("Connect to Neo4j before loading USE/SOIL files.");
            return;
        }
        if (usePath.getText().isBlank() || soilPath.getText().isBlank()) {
            warn("Both USE and SOIL files are required.");
            return;
        }
        // Chỉ nhận quyền chạy khi cờ đang false và đổi sang true trong một thao tác nguyên tử.
        if (!queryRunning.compareAndSet(false, true)) {
            status("Another workflow operation is still running.");
            return;
        }

        Path modelPath = Path.of(usePath.getText().trim());
        Path snapshotPath = Path.of(soilPath.getText().trim());
        Path constraintsPath = oclPath.getText().isBlank() ? null : Path.of(oclPath.getText().trim());
        clearLoaded();
        load.setEnabled(false);
        busy(true);
        status("Reading USE/SOIL files and building the canonical graph in the background …");

        // Đọc file ở luồng nền để không chặn luồng giao diện.
        runInBackground(() -> {
            Result<ModelInputBundle> loaded = UseSoilInput.load(modelPath, snapshotPath, constraintsPath);
            if (loaded.isFailure()) {
                throw new WorkflowException("Load failed:\n" + diagnostics(loaded));
            }
            return new LoadPreparation(loaded.value(), constraintsPath);
        // Đọc file thành công mới bắt đầu ghi Neo4j; lỗi đọc file sẽ chưa thay đổi dữ liệu database.
        }, prepared -> materializeLoadedGraph(connection, prepared), failure -> {
            status(failure instanceof InterruptedException
                    ? "Load interrupted. Neo4j was not modified." : message(failure));
            finishWorkflow();
        // Callback cuối để trống vì bước ghi graph tiếp theo mới chịu trách nhiệm finishWorkflow().
        }, () -> {
        });
    }

    /**
     * Ghi schema và snapshot vào Neo4j ở luồng nền, rồi cập nhật graph và
     * invariant trên giao diện.
     */
    private void materializeLoadedGraph(ConnectedDriver connection, LoadPreparation prepared) {
        GraphModel graphModel = prepared.graph();
        status("Materializing " + graphModel.nodes().size() + " nodes and "
                + graphModel.relationships().size()
                + " relationships in Neo4j: schema phase → object snapshot phase …");
        // Ghi dữ liệu qua mạng ở luồng nền để giao diện tiếp tục phản hồi.
        runInBackground(() -> {
            long start = System.nanoTime();
            boolean changed;
            try (Session session = connection.driver().session(
                    SessionConfig.forDatabase(connection.database()))) {
                changed = Neo4jExecutionAdapter.materializeGraph(session, graphModel);
            }
            return new GraphLoadOutcome(elapsedMillis(start), changed);
        }, outcome -> {
            inputRef.set(prepared);
            // Chỉ đánh dấu đã nạp sau khi bước ghi Neo4j thành công; Execute dựa vào dấu này.
            materializedRef.set(new MaterializedGraph(connection, graphModel));
            graph.setGraph(graphModel);
            populateInvariants(prepared.input().invariants());
            translate.setEnabled(!prepared.input().invariants().isEmpty());
            if (!prepared.input().invariants().isEmpty()) {
                selectedInvariant = qualifiedName(prepared.input().invariants().get(0));
            }
            status((outcome.changed()
                    ? "Graph loaded into Neo4j successfully in "
                    : "Graph is unchanged; reused the existing Neo4j namespace in ")
                    + outcome.elapsedMillis() + " ms."
                    + "\nNamespace: " + graphModel.modelKey()
                    + "\nClasses: " + prepared.input().schema().classes().size()
                    + "   Associations: " + prepared.input().schema().associations().size()
                    + "\nObjects: " + prepared.input().snapshot().objects().size()
                    + "   Links: " + prepared.input().snapshot().links().size()
                    + "\nInvariants: " + prepared.input().invariants().size());
            footerStatus.setText("Graph loaded \u2014 select an invariant, then 3. Generate Cypher");
        }, failure -> {
            if (failure instanceof InterruptedException) {
                status("Neo4j materialization interrupted.");
            } else {
                materializedRef.set(null);
                status("Neo4j materialization failed: " + message(failure));
            }
        }, this::finishWorkflow);
    }

    /**
     * Giải phóng cờ tác vụ và khôi phục trạng thái nút nạp sau khi hoàn tất
     * hoặc gặp lỗi.
     */
    private void finishWorkflow() {
        queryRunning.set(false);
        load.setEnabled(driverRef.get() != null);
        busy(false);
    }

    /**
     * Biên dịch invariant đã chọn rồi hiển thị Cypher và tham số tương ứng.
     */
    private void compileSelected() {
        if (queryRunning.get()) {
            status("A query is still running. Wait before compiling another invariant.");
            return;
        }
        LoadPreparation prepared = inputRef.get();
        ModelInputBundle input = prepared == null ? null : prepared.input();
        if (input == null) {
            warn("Load files first.");
            return;
        }
        String name = selectedInvariant;
        if (name.isEmpty() || input.invariants().stream().noneMatch(i -> qualifiedName(i).equals(name))) {
            warn("Choose an invariant from the loaded list.");
            return;
        }
        busy(true);
        status("Translating '" + name + "' …");
        try {
            FileCompilation compiled = compilationRef.get();
            // Dùng lại kết quả chỉ khi vẫn cùng đối tượng input và cùng tên invariant; nếu đổi thì biên dịch lại.
            if (compiled == null || compiled.input() != input
                    || !qualifiedName(compiled.sourceInvariant()).equals(name)) {
                clearCompilation();
                Result<FileCompilation> result = ModelInputCompiler.compile(input, name, CYPHER_5);
                if (result.isFailure()) {
                    status("Translation failed:\n" + diagnostics(result));
                    return;
                }
                compiled = result.value();
                compilationRef.set(compiled);
            }
            translate.setEnabled(true);
            // Editor hiển thị truy vấn sinh từ compiler. Execute bên dưới dùng artifact đã biên dịch,
            // không lấy nội dung sửa tay trong editor để chạy.
            cypher.setText(compiled.serializedCypher().cypherText());
            cypher.setCaretPosition(0);
            ConnectedDriver connection = driverRef.get();
            execute.setEnabled(connection != null && isMaterialized(connection, prepared.graph()));
            status("Translated '" + name + "' successfully.\nDialect: Cypher 5\nParameters: " + compiled.serializedCypher().parameters());
        } catch (Exception ex) {
            status("Compilation error: " + message(ex));
        } finally {
            busy(false);
        }
    }

    /**
     * Chạy Cypher trên graph đã nạp và đối chiếu tập đối tượng vi phạm với kết
     * quả USE.
     */
    private void executeQuery() {
        FileCompilation compiled = compilationRef.get();
        ConnectedDriver c = driverRef.get();
        LoadPreparation prepared = inputRef.get();
        if (compiled == null || prepared == null) {
            warn("Generate Cypher first (3. Generate Cypher).");
            return;
        }
        Serializer.Serialized serialized = compiled.serializedCypher();
        GraphModel graphModel = prepared.graph();
        if (c == null) {
            warn("Connect to Neo4j first.");
            return;
        }
        if (!isMaterialized(c, graphModel)) {
            execute.setEnabled(false);
            warn("The loaded snapshot is not materialized in the current Neo4j connection. Click '2. Load Graph' first.");
            return;
        }
        if (!queryRunning.compareAndSet(false, true)) {
            status("A query is already running.");
            return;
        }

        Path modelPath = prepared.input().schemaPath();
        Path snapshotPath = prepared.input().snapshotPath();
        Path constraintsPath = prepared.oclPath();
        // Chụp lựa chọn hiện tại trước khi chuyển sang luồng nền để kết quả gắn đúng invariant.
        String invariant = selectedInvariant;
        execute.setEnabled(false);
        busy(true);
        status("Starting Neo4j execution in the background …");

        // Chạy truy vấn và đánh giá USE ở luồng nền rồi cập nhật giao diện trên EDT.
        runInBackground(() -> {
            long totalStart = System.nanoTime();
            try (Session session = c.driver().session(SessionConfig.forDatabase(c.database()))) {
                statusLater("Executing generated Cypher against the graph loaded in Neo4j …");
                long queryStart = System.nanoTime();
                Result<Neo4jExecutionAdapter.ExecutionResult> run
                        // Map.of() là tập tham số công khai rỗng; tham số sinh tự động nằm trong serialized.
                        = Neo4jExecutionAdapter.execute(session, serialized, Map.of(), graphModel);
                long queryMillis = elapsedMillis(queryStart);
                if (run.isFailure()) {
                    return new QueryOutcome(false, List.of(),
                            "Execution failed:\n" + diagnostics(run), elapsedMillis(totalStart));
                }

                List<String> violations = run.value().violationIds();
                StringBuilder report = new StringBuilder("Query executed successfully.\n\nViolations (")
                        .append(violations.size()).append("):\n");
                if (violations.isEmpty()) {
                    report.append("  (no violating objects)\n");
                } else {
                    violations.forEach(id -> report.append("  - ").append(id).append('\n'));
                }

                long useMillis = 0;
                statusLater("Comparing the result with USE …");
                try {
                    // Dùng lại kết quả USE của cùng snapshot khi kiểm tra invariant khác.
                    UseEvaluationAdapter.Result useResult = useEvaluationRef.get();
                    if (useResult == null) {
                        long useStart = System.nanoTime();
                        useResult = constraintsPath == null
                                ? UseEvaluationAdapter.evaluate(modelPath, snapshotPath)
                                : UseEvaluationAdapter.evaluate(modelPath, constraintsPath, snapshotPath);
                        useMillis = elapsedMillis(useStart);
                        useEvaluationRef.compareAndSet(null, useResult);
                    }
                    // Đổi danh sách thành tập để so sánh ID không phụ thuộc thứ tự hay phần tử lặp.
                    // TreeSet còn sắp xếp ID để báo cáo dễ đối chiếu.
                    Set<String> neo = new TreeSet<>(violations);
                    Set<String> useIds = new TreeSet<>(useResult.violationsFor(invariant));
                    boolean equal = neo.equals(useIds);
                    report.append("\nUSE ↔ Neo4j comparison: ").append(equal ? "PASS" : "MISMATCH").append('\n')
                            .append("USE violations: ").append(useIds).append('\n')
                            .append("Neo4j violations: ").append(neo).append('\n');
                    if (!equal) {
                        report.append("Only in USE: ").append(difference(useIds, neo)).append('\n')
                                .append("Only in Neo4j: ").append(difference(neo, useIds)).append('\n');
                    }
                } catch (Exception comparisonFailure) {
                    report.append("\nUSE ↔ Neo4j comparison: UNAVAILABLE\n")
                            .append(message(comparisonFailure)).append('\n');
                }
                long totalMillis = elapsedMillis(totalStart);
                report.append("\nTiming:\n")
                        .append("  Graph materialization: completed during Load Graph\n")
                        .append("  Cypher execution: ").append(queryMillis).append(" ms\n")
                        .append("  USE evaluation: ")
                        .append(useMillis == 0 ? "reused/unavailable" : useMillis + " ms").append('\n')
                        .append("  Total: ").append(totalMillis).append(" ms\n")
                        .append("\nCypher:\n").append(serialized.cypherText()).append('\n');
                // success=true nghĩa là truy vấn Neo4j chạy thành công; đối chiếu USE vẫn có thể MISMATCH/UNAVAILABLE.
                return new QueryOutcome(true, violations, report.toString(), totalMillis);
            }
        }, outcome -> {
            resultText.setText(outcome.report());
            resultText.setCaretPosition(0);
            populateResults(outcome.violations());
            if (outcome.success()) {
                status("Execution complete in " + outcome.totalMillis() + " ms. Violations: "
                        + outcome.violations().size() + " (queried preloaded graph)");
            } else {
                status("Execution failed after " + outcome.totalMillis()
                        + " ms. See Result / Text.");
            }
        }, failure -> {
            if (failure instanceof InterruptedException) {
                status("Execution interrupted.");
            } else {
                resultText.setText("Execution error: " + message(failure));
                status("Execution error: " + message(failure));
            }
        }, () -> {
            queryRunning.set(false);
            ConnectedDriver currentConnection = driverRef.get();
            LoadPreparation currentInput = inputRef.get();
            execute.setEnabled(currentConnection != null && currentInput != null
                    && compilationRef.get() != null
                    && isMaterialized(currentConnection, currentInput.graph()));
            busy(false);
        });
    }

    /**
     * Dựng lại danh sách invariant, mặc định chọn phần tử đầu tiên nếu có.
     */
    private void populateInvariants(List<SourceInvariant> invariants) {
        invariantRows.removeAll();
        GridBagConstraints g = new GridBagConstraints();
        g.gridx = 0;
        g.weightx = 1;
        g.fill = GridBagConstraints.HORIZONTAL;
        // ButtonGroup quản lý chọn duy nhất giữa các nút radio; bản thân nó không phải thành phần hiển thị.
        ButtonGroup group = new ButtonGroup();
        // Chọn invariant theo Context::Name; nhãn chỉ hiện context khi có tên trùng.
        Map<String, Long> nameCounts = invariants.stream().collect(java.util.stream.Collectors.groupingBy(
                SourceInvariant::name, java.util.stream.Collectors.counting()));
        int row = 0;
        for (SourceInvariant invariant : invariants) {
            g.gridy = row++;
            String label = nameCounts.get(invariant.name()) > 1 ? qualifiedName(invariant) : invariant.name();
            invariantRows.add(invariantRow(group, label, qualifiedName(invariant), row == 1), g);
        }
        g.gridy = row;
        g.weighty = 1;
        g.fill = GridBagConstraints.BOTH;
        // Thành phần trống nhận chiều cao dư (weighty=1), đẩy các invariant lên phía trên.
        invariantRows.add(Box.createGlue(), g);
        // revalidate yêu cầu tính lại bố cục sau khi thêm/xóa thành phần; repaint yêu cầu vẽ lại.
        invariantRows.revalidate();
        invariantRows.repaint();
    }

    /**
     * Tạo một hàng chọn invariant bằng nút radio; ButtonGroup giữ chỉ một lựa
     * chọn.
     */
    private JPanel invariantRow(ButtonGroup group, String label, String name, boolean checked) {
        JPanel row = panel(new BorderLayout(), EDITOR);
        row.setBorder(BorderFactory.createEmptyBorder(1, 4, 1, 4));
        JRadioButton choice = new JRadioButton(label, checked);
        choice.setBackground(EDITOR);
        choice.setForeground(TEXT);
        choice.setFocusPainted(false);
        choice.addActionListener(e -> selectInvariant(name));
        group.add(choice);
        row.add(choice, BorderLayout.CENTER);
        return row;
    }

    /**
     * Tên đầy đủ Context::Name, duy nhất kể cả khi hai context có invariant
     * trùng tên.
     */
    private static String qualifiedName(SourceInvariant invariant) {
        return invariant.contextClassKey() + "::" + invariant.name();
    }

    /**
     * Ghi nhận invariant được chọn và xóa kết quả dịch cũ khi đổi lựa chọn.
     */
    private void selectInvariant(String name) {
        if (!name.equals(selectedInvariant)) {
            selectedInvariant = name;
            clearCompilation();
        }
        status("Selected invariant '" + name + "'. Next: 3. Generate Cypher.");
    }

    /**
     * Thay nội dung bảng bằng danh sách ID các đối tượng vi phạm.
     */
    private void populateResults(List<String> ids) {
        resultModel.setRowCount(0);
        for (int i = 0; i < ids.size(); i++) {
            resultModel.addRow(new Object[]{i + 1, ids.get(i), "Violation"});

        }
    }

    /**
     * Lọc bảng bằng biểu thức chính quy không phân biệt hoa thường; bỏ qua mẫu
     * chưa hợp lệ.
     */
    private void filter(String value) {
        try {
            // null bỏ bộ lọc; (?i) không phân biệt hoa thường. Nội dung người dùng được hiểu là regex.
            resultSorter.setRowFilter(value.isBlank() ? null : RowFilter.regexFilter("(?i)" + value));
        } catch (java.util.regex.PatternSyntaxException ignored) {
        }
    }

    /**
     * Xóa bộ nhớ đệm biên dịch, Cypher và kết quả khi đầu vào hoặc invariant
     * thay đổi.
     */
    private void clearCompilation() {
        compilationRef.set(null);
        execute.setEnabled(false);
        cypher.setText("");
        resultText.setText("");
        resultModel.setRowCount(0);
    }

    /**
     * Hủy dữ liệu đã nạp và mọi kết quả phụ thuộc trước khi đọc bộ file mới.
     */
    private void clearLoaded() {
        // Nạp bộ file mới phải xóa cả cache USE và kết quả dịch để không tái sử dụng dữ liệu cũ.
        inputRef.set(null);
        materializedRef.set(null);
        useEvaluationRef.set(null);
        translate.setEnabled(false);
        clearCompilation();
        invariantRows.removeAll();
        graph.setGraph(null);
    }

    /**
     * Hiển thị thông báo từ luồng nền: chuyển sang EDT trước khi cập nhật giao
     * diện.
     */
    private void statusLater(String value) {
        SwingUtilities.invokeLater(() -> status(value));
    }

    /**
     * Hiển thị thông báo đầy đủ ở khung Status và dòng đầu tiên ở thanh trạng
     * thái.
     */
    private void status(String value) {
        statusText.setText(value);
        statusText.setCaretPosition(statusText.getDocument().getLength());
        footerStatus.setText(value.lines().findFirst().orElse(""));
    }

    /**
     * Đổi con trỏ sang biểu tượng chờ trong lúc xử lý.
     */
    private void busy(boolean yes) {
        setCursor(Cursor.getPredefinedCursor(yes ? Cursor.WAIT_CURSOR : Cursor.DEFAULT_CURSOR));
    }

    /**
     * Ghép các thông báo chẩn đoán của một kết quả lỗi để hiển thị cho người
     * dùng.
     */
    private String diagnostics(Result<?> r) {
        return r.diagnostics().stream().map(Object::toString).reduce((a, b) -> a + "\n" + b).orElse("Unknown error");
    }

    /**
     * Tính thời gian đã trôi qua theo mili giây từ mốc System.nanoTime().
     */
    private static long elapsedMillis(long startNanos) {
        return (System.nanoTime() - startNanos) / 1_000_000L;
    }

    /**
     * Xác nhận đúng graph đã được nạp qua đúng đối tượng kết nối hiện tại.
     */
    private boolean isMaterialized(ConnectedDriver connection, GraphModel graphModel) {
        MaterializedGraph current = materializedRef.get();
        // == so sánh danh tính đối tượng: phải đúng kết nối và graph đã ghi, không chỉ trùng tên.
        return current != null && current.connection() == connection && current.graph() == graphModel;
    }

    /**
     * Tạo truy vấn độc lập với tham số đã thay bằng giá trị để chạy trong Neo4j
     * Browser.
     */
    private String desktopCypher() {
        FileCompilation compiled = compilationRef.get();
        if (compiled == null) {
            return cypher.getText();
        }
        // Thay tham số sinh tự động bằng giá trị cụ thể để Copy/Export chạy được độc lập trong Browser.
        return Neo4jBrowserScript.selfContained(compiled.serializedCypher(), compiled.graph().graph());
    }

    /**
     * Sao chép truy vấn độc lập vào clipboard của hệ điều hành.
     */
    private void copyDesktopCypher() {
        try {
            String query = desktopCypher();
            if (query.isBlank()) {
                warn("There is no generated Cypher to copy.");
                return;
            }
            Toolkit.getDefaultToolkit().getSystemClipboard()
                    .setContents(new StringSelection(query), null);
            status("Copied a self-contained Cypher query. Generated parameters were inlined for Neo4j Desktop/Browser.");
        } catch (IllegalArgumentException failure) {
            warn("Cannot create a standalone query: " + message(failure));
        }
    }

    /**
     * Xuất truy vấn độc lập ra file Cypher.
     */
    private void exportDesktopCypher() {
        try {
            export(desktopCypher(), "query.cypher", "cypher");
        } catch (IllegalArgumentException failure) {
            warn("Cannot export a standalone query: " + message(failure));
        }
    }

    /**
     * Mở hộp thoại chọn nơi lưu và ghi nội dung văn bản ra file.
     */
    private void export(String value, String name, String extension) {
        if (value.isBlank()) {
            warn("There is no content to export.");
            return;
        }
        JFileChooser chooser = new JFileChooser();
        chooser.setSelectedFile(new java.io.File(name));
        chooser.setFileFilter(new FileNameExtensionFilter(extension + " files", extension));
        if (chooser.showSaveDialog(this) == JFileChooser.APPROVE_OPTION) try {
            Files.writeString(chooser.getSelectedFile().toPath(), value);
            status("Exported " + chooser.getSelectedFile());
        } catch (IOException ex) {
            JOptionPane.showMessageDialog(this, "Export failed: " + message(ex), "OCL2Cypher", JOptionPane.ERROR_MESSAGE);
        }
    }

    /**
     * Tạo nút chọn file, giới hạn phần mở rộng và điền đường dẫn tuyệt đối vào
     * ô đích.
     */
    private JButton browse(JTextField target, String extension) {
        JButton b = button("Browse", false);
        b.addActionListener(e -> {
            JFileChooser chooser = new JFileChooser();
            chooser.setAcceptAllFileFilterUsed(false);
            chooser.setFileFilter(new FileNameExtensionFilter(extension + " files", extension));
            if (chooser.showOpenDialog(this) == JFileChooser.APPROVE_OPTION) {
                target.setText(chooser.getSelectedFile().getAbsolutePath());

            }
        });
        return b;
    }

    /**
     * Lấy thông báo ngoại lệ; dùng tên lớp ngoại lệ nếu không có thông báo.
     */
    private static String message(Throwable t) {
        return t.getMessage() == null || t.getMessage().isBlank() ? t.getClass().getSimpleName() : t.getMessage();
    }

    /**
     * Hiển thị hộp thoại cảnh báo cho thao tác chưa đủ điều kiện hoặc dữ liệu
     * chưa hợp lệ.
     */
    private void warn(String text) {
        JOptionPane.showMessageDialog(this, text, "OCL2Cypher", JOptionPane.WARNING_MESSAGE);
    }

    /**
     * Lấy các ID chỉ xuất hiện trong tập bên trái, phục vụ báo cáo chênh lệch.
     */
    private static Set<String> difference(Set<String> left, Set<String> right) {
        Set<String> out = new TreeSet<>(left);
        out.removeAll(right);
        return out;
    }

    /**
     * Chạy công việc ở luồng nền; các callback chạy trên EDT sau khi công việc
     * kết thúc. onFailure nhận nguyên nhân gốc, hoặc InterruptedException nếu
     * luồng bị ngắt.
     */
    // T là kiểu kết quả công việc nền; Callable trả T, Consumer nhận kết quả/lỗi, Runnable không nhận dữ liệu.
    private <T> void runInBackground(Callable<T> work, Consumer<T> onSuccess,
            Consumer<Throwable> onFailure, Runnable always) {
        new SwingWorker<T, Void>() {
            @Override
            protected T doInBackground() throws Exception {
                // Chạy trong worker thread; không sửa trực tiếp các thành phần Swing ở đây.
                return work.call();
            }

            @Override
            protected void done() {
                try {
                    // done chạy trên EDT khi worker đã kết thúc. get lấy kết quả hoặc phát sinh ngoại lệ của tác vụ.
                    onSuccess.accept(get());
                } catch (InterruptedException interrupted) {
                    Thread.currentThread().interrupt();
                    onFailure.accept(interrupted);
                } catch (ExecutionException failure) {
                    // ExecutionException bọc lỗi của worker; lấy nguyên nhân gốc để hiển thị thông báo thực tế.
                    onFailure.accept(failure.getCause());
                } finally {
                    // Luôn dọn trạng thái sau thành công hoặc thất bại, ví dụ bật lại nút và bỏ con trỏ chờ.
                    always.run();
                }
            }
        }.execute();
    }

    /**
     * Dừng đồng hồ và đóng kết nối Neo4j khi cửa sổ công cụ được đóng.
     */
    @Override
    public void dispose() {
        disposed = true;
        // Timer Swing giữ tham chiếu tới cửa sổ qua callback; dừng timer khi đóng để giải phóng được cửa sổ.
        clockTimer.stop();
        ConnectedDriver c = driverRef.getAndSet(null);
        if (c != null) {
            c.driver().close();

        }
        super.dispose();
    }

    /**
     * Gói dữ liệu sau khi đọc file: mô hình (kèm graph chuẩn bị sẵn) và đường
     * dẫn OCL tùy chọn.
     */
    private record LoadPreparation(ModelInputBundle input, Path oclPath) {

        GraphModel graph() {
            return input.preparedGraph().graph();
        }
    }

    /**
     * Ghép driver với tên database để mọi phiên truy vấn dùng cùng cấu hình kết
     * nối.
     */
    private record ConnectedDriver(Driver driver, String database) {

        private ConnectedDriver {
            Objects.requireNonNull(driver);
            Objects.requireNonNull(database);
        }
    }

    /**
     * Đánh dấu graph đã được ghi thành công qua một kết nối cụ thể.
     */
    private record MaterializedGraph(ConnectedDriver connection, GraphModel graph) {

    }

    /**
     * Kết quả nạp graph: thời gian xử lý và dữ liệu trong Neo4j có thay đổi hay
     * không.
     */
    private record GraphLoadOutcome(long elapsedMillis, boolean changed) {

    }

    /**
     * Chuyển lỗi chuẩn bị dữ liệu từ tác vụ nền sang phần cập nhật giao diện.
     */
    private static final class WorkflowException extends RuntimeException {

        private WorkflowException(String message) {
            super(message);
        }
    }

    /**
     * Kết quả truy vấn gồm trạng thái, ID vi phạm, báo cáo đối chiếu và tổng
     * thời gian.
     */
    private record QueryOutcome(boolean success, List<String> violations, String report,
            long totalMillis) {

        private QueryOutcome {
            // Tạo danh sách bất biến để kết quả không bị sửa từ nơi đang giữ danh sách đầu vào.
            violations = List.copyOf(violations);
        }
    }

}
