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
import org.uet.dse.ocl2cypher.graph.GraphBuilder;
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
import java.awt.geom.*;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.*;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicReference;

/** Dark, three-column OCL2Cypher workbench embedded in USE. */
public class Ocl2CypherDialog extends JDialog {
    private final JTextField uri = field(Neo4jExecutionAdapter.DEFAULT_URI);
    private final JTextField database = field(Neo4jExecutionAdapter.DEFAULT_DATABASE);
    private final JTextField user = field(Neo4jExecutionAdapter.DEFAULT_USER);
    private final JPasswordField password = passwordField();
    private final JLabel connectionStatus = smallLabel("Not connected");
    private final JButton connect = button("1. Connect", true);
    private final JTextField usePath = field("");
    private final JTextField soilPath = field("");
    private final JTextField oclPath = field("");
    private final JTextField invariantName = field("");
    private final JPanel invariantRows = panel(new GridBagLayout(), SURFACE);

    private final JButton load = button("2. Load Graph", true);
    private final JButton translate = button("3. Generate Cypher", true);
    private final JButton execute = button("4. Execute Query", true);
    private final JButton copyCypher = button("Copy Cypher", false);
    private final JButton exportCypher = button("Export Cypher\u2026", false);
    private final JButton exportResult = button("Export Result\u2026", false);

    private final JTextArea cypher = area(true, new Color(0, 0, 128));
    private final JTextArea resultText = area(false, TEXT);
    private final JTextArea statusText = area(false, TEXT);
    private final JLabel footerStatus = smallLabel("Ready");
    private final JLabel clock = smallLabel("");
    private final GraphCanvas graph = new GraphCanvas();

    private final DefaultTableModel resultModel = new DefaultTableModel(
            new Object[]{"#", "USE ID", "Result"}, 0) {
        @Override public boolean isCellEditable(int row, int column) { return false; }
    };
    private final JTable resultTable = new JTable(resultModel);
    private final TableRowSorter<DefaultTableModel> resultSorter = new TableRowSorter<>(resultModel);

    private final AtomicReference<ConnectedDriver> driverRef = new AtomicReference<>();
    private final AtomicReference<LoadPreparation> inputRef = new AtomicReference<>();
    private final AtomicReference<FileCompilation> compilationRef = new AtomicReference<>();
    private final AtomicReference<Serializer.Serialized> serializedRef = new AtomicReference<>();
    private final AtomicReference<MaterializedGraph> materializedRef = new AtomicReference<>();
    private final AtomicReference<UseEvaluationAdapter.Result> useEvaluationRef = new AtomicReference<>();
    private final AtomicBoolean queryRunning = new AtomicBoolean();

    public Ocl2CypherDialog(MainWindow parent, org.tzi.use.main.Session ignored) {
        super(parent, "OCL2Cypher", false);
        initUi();
    }

    private void initUi() {
        setDefaultCloseOperation(DISPOSE_ON_CLOSE);
        getContentPane().setBackground(WINDOW);
        setLayout(new BorderLayout());
        setSize(1280, 760);
        setMinimumSize(new Dimension(1024, 620));
        add(topBar(), BorderLayout.NORTH);
        add(workspace(), BorderLayout.CENTER);
        add(footer(), BorderLayout.SOUTH);
        connect.addActionListener(e -> toggleConnection());
        load.addActionListener(e -> loadFiles());
        translate.addActionListener(e -> compileSelected(true));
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
        new javax.swing.Timer(1000, e -> clock.setText(
                LocalTime.now().format(DateTimeFormatter.ofPattern("HH:mm")))).start();
        setLocationRelativeTo(getParent());
    }

    private JComponent topBar() {
        JPanel bar = panel(new BorderLayout(10, 0), WINDOW);
        bar.setBorder(BorderFactory.createCompoundBorder(
                BorderFactory.createMatteBorder(0, 0, 1, 0, BORDER), BorderFactory.createEmptyBorder(2, 4, 2, 4)));
        JPanel workflow = panel(new FlowLayout(FlowLayout.LEFT, 6, 4), WINDOW);
        workflow.add(connect); workflow.add(load); workflow.add(translate); workflow.add(execute);
        JPanel outputs = panel(new FlowLayout(FlowLayout.RIGHT, 6, 4), WINDOW);
        outputs.add(copyCypher); outputs.add(exportCypher); outputs.add(exportResult);
        bar.add(workflow, BorderLayout.WEST); bar.add(outputs, BorderLayout.EAST);
        return bar;
    }

    private JComponent workspace() {
        JSplitPane centerRight = split(JSplitPane.HORIZONTAL_SPLIT, centerColumn(), rightColumn(), .66);
        JSplitPane all = split(JSplitPane.HORIZONTAL_SPLIT, leftColumn(), centerRight, .315);
        SwingUtilities.invokeLater(() -> { all.setDividerLocation(.315); centerRight.setDividerLocation(.66); });
        return all;
    }

    private JComponent leftColumn() {
        JPanel p = panel(new GridBagLayout(), WINDOW);
        p.setBorder(BorderFactory.createEmptyBorder(7, 5, 7, 4));
        GridBagConstraints g = new GridBagConstraints();
        g.gridx = 0; g.fill = GridBagConstraints.BOTH; g.weightx = 1; g.insets = new Insets(0, 0, 7, 0);
        g.gridy = 0; p.add(connectionCard(), g);
        g.gridy = 1; p.add(filesCard(), g);
        g.gridy = 2; g.weighty = 1; g.insets = new Insets(0, 0, 0, 0); p.add(invariantsCard(), g);
        return p;
    }

    private JComponent connectionCard() {
        JPanel content = panel(new GridBagLayout(), SURFACE);
        GridBagConstraints g = formGbc();
        addRow(content, g, 0, "URI", uri, null);
        JPanel credentials = panel(new GridLayout(1, 3, 7, 0), SURFACE);
        credentials.add(labelled("Database", database)); credentials.add(labelled("User", user));
        credentials.add(labelled("Password", password));
        g.gridx = 0; g.gridy = 1; g.gridwidth = 3; g.weightx = 1; content.add(credentials, g);
        g.gridy = 2; g.insets = new Insets(6, 0, 0, 0); content.add(connectionStatus, g);
        return card("Neo4j Connection", null, content);
    }

    private JComponent filesCard() {
        JPanel content = panel(new GridBagLayout(), SURFACE);
        GridBagConstraints g = formGbc();
        addRow(content, g, 0, "USE File", usePath, browse(usePath, "use"));
        addRow(content, g, 1, "SOIL File", soilPath, browse(soilPath, "soil"));
        addRow(content, g, 2, "OCL File", oclPath, browse(oclPath, "ocl"));
        oclPath.setToolTipText("Optional: extra invariants in a separate .ocl file");
        return card("Input Files", null, content);
    }

    private JComponent invariantsCard() {
        invariantRows.setBackground(EDITOR);
        JScrollPane rows = scroll(invariantRows);
        return card("Invariants", null, rows);
    }

    private JComponent centerColumn() {
        JSplitPane p = split(JSplitPane.VERTICAL_SPLIT, graphCard(), cypherCard(), .56);
        p.setBorder(BorderFactory.createEmptyBorder(7, 0, 7, 0));
        SwingUtilities.invokeLater(() -> p.setDividerLocation(.56));
        return p;
    }

    private JComponent graphCard() {
        JPanel tools = panel(new FlowLayout(FlowLayout.RIGHT, 4, 0), SURFACE);
        JButton schema = button("Schema", false);
        schema.setToolTipText("Return to the class overview");
        JButton plus = small("+", "Zoom in"), minus = small("\u2212", "Zoom out"),
                fit = small("Fit", "Fit the graph to the view"), legend = small("Legend", "Show / hide the legend");
        schema.addActionListener(e -> graph.resetToSchema());
        plus.addActionListener(e -> graph.zoomBy(1.18)); minus.addActionListener(e -> graph.zoomBy(1 / 1.18));
        fit.addActionListener(e -> graph.fit()); legend.addActionListener(e -> graph.toggleLegend());
        tools.add(schema); tools.add(plus); tools.add(minus); tools.add(fit); tools.add(legend);
        return card("Graph View", tools, graph);
    }

    private JComponent cypherCard() {
        JScrollPane editor = scroll(cypher); editor.setRowHeaderView(new LineNumbers(cypher));
        return card("Cypher Editor", null, editor);
    }

    private JComponent rightColumn() {
        JSplitPane p = split(JSplitPane.VERTICAL_SPLIT, resultCard(), card("Status", null, scroll(statusText)), .66);
        p.setBorder(BorderFactory.createEmptyBorder(7, 5, 7, 5));
        SwingUtilities.invokeLater(() -> p.setDividerLocation(.66));
        return p;
    }

    private JComponent resultCard() {
        styleTable(resultTable); resultTable.setRowSorter(resultSorter);
        JTextField filter = field("");
        filter.getDocument().addDocumentListener(new DocumentListener() {
            public void insertUpdate(DocumentEvent e) { filter(filter.getText()); }
            public void removeUpdate(DocumentEvent e) { filter(filter.getText()); }
            public void changedUpdate(DocumentEvent e) { filter(filter.getText()); }
        });
        JPanel filterBar = panel(new BorderLayout(6, 0), SURFACE);
        filterBar.setBorder(BorderFactory.createEmptyBorder(0, 0, 5, 0));
        filterBar.add(smallLabel("Filter"), BorderLayout.WEST); filterBar.add(filter, BorderLayout.CENTER);
        JPanel table = panel(new BorderLayout(), SURFACE); table.add(filterBar, BorderLayout.NORTH); table.add(scroll(resultTable));
        JTabbedPane tabs = new JTabbedPane(); tabs.setBackground(SURFACE); tabs.setForeground(TEXT);
        tabs.addTab("Query Results", table); tabs.addTab("Text / JSON", scroll(resultText));
        return card("Result", null, tabs);
    }

    private JComponent footer() {
        JPanel p = panel(new BorderLayout(), SURFACE_2);
        p.setPreferredSize(new Dimension(100, 27));
        p.setBorder(BorderFactory.createCompoundBorder(BorderFactory.createMatteBorder(1, 0, 0, 0, BORDER), BorderFactory.createEmptyBorder(4, 8, 4, 8)));
        JPanel state = panel(new BorderLayout(5, 0), SURFACE_2);
        JLabel dot = new JLabel("●"); dot.setForeground(OK);
        state.add(dot, BorderLayout.WEST); state.add(footerStatus, BorderLayout.CENTER);
        p.add(state, BorderLayout.CENTER); p.add(clock, BorderLayout.EAST); return p;
    }

    private void toggleConnection() {
        if (queryRunning.get()) {
            status("A query is still running. Wait before changing the connection.");
            return;
        }
        if (driverRef.get() == null) connect(); else disconnect();
    }

    private void connect() {
        String u = uri.getText().trim(), db = database.getText().trim(), usr = user.getText().trim();
        if (u.isEmpty() || db.isEmpty() || usr.isEmpty()) { warn("URI, database and user are required."); return; }
        busy(true); status("Connecting to " + u + " / " + db + " …");
        try {
            Driver driver = GraphDatabase.driver(u, AuthTokens.basic(usr, new String(password.getPassword())));
            try { driver.verifyConnectivity(); try (Session s = driver.session(SessionConfig.forDatabase(db))) { s.run("RETURN 1").consume(); } }
            catch (RuntimeException failure) { driver.close(); throw failure; }
            driverRef.set(new ConnectedDriver(driver, db)); materializedRef.set(null); connect.setText("Disconnect");
            connectionStatus.setText("Connected: " + db); connectionStatus.setForeground(OK);
            load.setEnabled(true);
            execute.setEnabled(false);
            status("Connection established. Load the USE/SOIL snapshot into Neo4j next.");
        } catch (Exception ex) { connectionStatus.setText("Failed to connect"); connectionStatus.setForeground(ERROR_COLOR); status("Connection failed: " + message(ex)); }
        finally { busy(false); }
    }

    private void disconnect() {
        ConnectedDriver c = driverRef.getAndSet(null); if (c != null) c.driver().close();
        materializedRef.set(null);
        connect.setText("1. Connect"); connectionStatus.setText("Not connected"); connectionStatus.setForeground(ERROR_COLOR);
        load.setEnabled(false);
        execute.setEnabled(false);
        status("Disconnected from Neo4j. Reconnect and load the snapshot before executing Cypher.");
    }

    private void loadFiles() {
        ConnectedDriver connection = driverRef.get();
        if (connection == null) { warn("Connect to Neo4j before loading USE/SOIL files."); return; }
        if (usePath.getText().isBlank() || soilPath.getText().isBlank()) { warn("Both USE and SOIL files are required."); return; }
        if (!queryRunning.compareAndSet(false, true)) { status("Another workflow operation is still running."); return; }

        Path modelPath = Path.of(usePath.getText().trim());
        Path snapshotPath = Path.of(soilPath.getText().trim());
        Path constraintsPath = oclPath.getText().isBlank() ? null : Path.of(oclPath.getText().trim());
        clearLoaded();
        load.setEnabled(false);
        busy(true);
        status("Reading USE/SOIL files and building the canonical graph in the background …");

        new SwingWorker<LoadPreparation, String>() {
            @Override protected LoadPreparation doInBackground() {
                Result<ModelInputBundle> loaded = UseSoilInput.load(modelPath, snapshotPath, constraintsPath);
                if (loaded.isFailure()) throw new WorkflowException("Load failed:\n" + diagnostics(loaded));
                return new LoadPreparation(loaded.value(), loaded.value().preparedGraph(), constraintsPath);
            }

            @Override protected void process(List<String> messages) {
                if (!messages.isEmpty()) status(messages.get(messages.size() - 1));
            }

            @Override protected void done() {
                try {
                    LoadPreparation prepared = get();
                    materializeLoadedGraph(connection, prepared);
                } catch (InterruptedException interrupted) {
                    Thread.currentThread().interrupt();
                    status("Load interrupted. Neo4j was not modified.");
                    finishWorkflow();
                } catch (ExecutionException failure) {
                    status(message(failure.getCause()));
                    finishWorkflow();
                }
            }
        }.execute();
    }

    private void materializeLoadedGraph(ConnectedDriver connection, LoadPreparation prepared) {
        GraphModel graphModel = prepared.graph().graph();
        status("Materializing " + graphModel.nodes().size() + " nodes and "
                + graphModel.relationships().size()
                + " relationships in Neo4j: schema phase → object snapshot phase …");
        new SwingWorker<GraphLoadOutcome, Void>() {
            @Override protected GraphLoadOutcome doInBackground() {
                long start = System.nanoTime();
                boolean changed;
                try (Session session = connection.driver().session(
                        SessionConfig.forDatabase(connection.database()))) {
                    changed = Neo4jExecutionAdapter.materializeGraph(session, graphModel);
                }
                return new GraphLoadOutcome(elapsedMillis(start), changed);
            }

            @Override protected void done() {
                try {
                    GraphLoadOutcome outcome = get();
                    inputRef.set(prepared);
                    materializedRef.set(new MaterializedGraph(connection, graphModel));
                    graph.setGraph(graphModel);
                    populateInvariants(prepared.input().invariants());
                    translate.setEnabled(!prepared.input().invariants().isEmpty());
                    if (!prepared.input().invariants().isEmpty()) {
                        invariantName.setText(prepared.input().invariants().get(0).name());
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
                } catch (InterruptedException interrupted) {
                    Thread.currentThread().interrupt();
                    status("Neo4j materialization interrupted.");
                } catch (ExecutionException failure) {
                    materializedRef.set(null);
                    status("Neo4j materialization failed: " + message(failure.getCause()));
                } finally {
                    finishWorkflow();
                }
            }
        }.execute();
    }

    private void finishWorkflow() {
        queryRunning.set(false);
        load.setEnabled(driverRef.get() != null);
        busy(false);
    }

    private void compileSelected(boolean showTranslation) {
        if (queryRunning.get()) { status("A query is still running. Wait before compiling another invariant."); return; }
        LoadPreparation prepared = inputRef.get();
        ModelInputBundle input = prepared == null ? null : prepared.input();
        if (input == null) { warn("Load files first."); return; }
        String name = invariantName.getText().trim();
        if (name.isEmpty() || input.invariants().stream().noneMatch(i -> i.name().equals(name))) { warn("Choose an invariant from the loaded list."); return; }
        busy(true); status((showTranslation ? "Translating '" : "Compiling '") + name + "' …");
        try {
            FileCompilation compiled = showTranslation ? compilationRef.get() : null;
            if (compiled == null || compiled.input() != input
                    || !compiled.sourceInvariant().name().equals(name)) {
                clearCompilation();
                Result<FileCompilation> result = ModelInputCompiler.compile(
                        input, name, CYPHER_5, prepared.graph());
                if (result.isFailure()) { status((showTranslation ? "Translation" : "Compilation") + " failed:\n" + diagnostics(result)); return; }
                compiled = result.value();
                compilationRef.set(compiled);
            }
            translate.setEnabled(true);
            if (showTranslation) {
                serializedRef.set(compiled.serializedCypher());
                cypher.setText(compiled.serializedCypher().cypherText()); cypher.setCaretPosition(0);
                ConnectedDriver connection = driverRef.get();
                execute.setEnabled(connection != null
                        && isMaterialized(connection, prepared.graph().graph()));
                status("Translated '" + name + "' successfully.\nDialect: Cypher 5\nParameters: " + compiled.serializedCypher().parameters());
            } else status("Compiled '" + name + "' successfully. The typed OCL expression is ready for Cypher 5 translation.");
        } catch (Exception ex) { status("Compilation error: " + message(ex)); }
        finally { busy(false); }
    }

    private void executeQuery() {
        Serializer.Serialized serialized = serializedRef.get(); ConnectedDriver c = driverRef.get();
        LoadPreparation prepared = inputRef.get();
        if (serialized == null || prepared == null) { warn("Generate Cypher first (3. Generate Cypher)."); return; }
        GraphBuilder.GraphBuildArtifact built = prepared.graph();
        if (c == null) { warn("Connect to Neo4j first."); return; }
        if (!isMaterialized(c, built.graph())) {
            execute.setEnabled(false);
            warn("The loaded snapshot is not materialized in the current Neo4j connection. Click '2. Load Graph' first.");
            return;
        }
        if (!queryRunning.compareAndSet(false, true)) { status("A query is already running."); return; }

        Path modelPath = prepared.input().schemaPath();
        Path snapshotPath = prepared.input().snapshotPath();
        Path constraintsPath = prepared.oclPath();
        String selectedInvariant = invariantName.getText().trim();
        execute.setEnabled(false);
        busy(true);
        status("Starting Neo4j execution in the background …");

        new SwingWorker<QueryOutcome, String>() {
            @Override protected QueryOutcome doInBackground() throws Exception {
                long totalStart = System.nanoTime();
                try (Session session = c.driver().session(SessionConfig.forDatabase(c.database()))) {
                    publish("Executing generated Cypher against the graph loaded in Neo4j …");
                    long queryStart = System.nanoTime();
                    Result<Neo4jExecutionAdapter.ExecutionResult> run =
                            Neo4jExecutionAdapter.execute(session, serialized, Map.of(), built.graph());
                    long queryMillis = elapsedMillis(queryStart);
                    if (run.isFailure()) {
                        return new QueryOutcome(false, List.of(),
                                "Execution failed:\n" + diagnostics(run), elapsedMillis(totalStart));
                    }

                    List<String> violations = run.value().violationIds();
                    StringBuilder report = new StringBuilder("Query executed successfully.\n\nViolations (")
                            .append(violations.size()).append("):\n");
                    if (violations.isEmpty()) report.append("  (no violating objects)\n");
                    else violations.forEach(id -> report.append("  - ").append(id).append('\n'));

                    long useMillis = 0;
                    publish("Comparing the result with USE …");
                    try {
                        UseEvaluationAdapter.Result useResult = useEvaluationRef.get();
                        if (useResult == null) {
                            long useStart = System.nanoTime();
                            useResult = constraintsPath == null
                                    ? UseEvaluationAdapter.evaluate(modelPath, snapshotPath)
                                    : UseEvaluationAdapter.evaluate(modelPath, constraintsPath, snapshotPath);
                            useMillis = elapsedMillis(useStart);
                            useEvaluationRef.compareAndSet(null, useResult);
                        }
                        Set<String> neo = new TreeSet<>(violations);
                        Set<String> useIds = new TreeSet<>(useResult.violationsFor(selectedInvariant));
                        boolean equal = neo.equals(useIds);
                        report.append("\nUSE ↔ Neo4j comparison: ").append(equal ? "PASS" : "MISMATCH").append('\n')
                                .append("USE violations: ").append(useIds).append('\n')
                                .append("Neo4j violations: ").append(neo).append('\n');
                        if (!equal) report.append("Only in USE: ").append(difference(useIds, neo)).append('\n')
                                .append("Only in Neo4j: ").append(difference(neo, useIds)).append('\n');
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
                    return new QueryOutcome(true, violations, report.toString(), totalMillis);
                }
            }

            @Override protected void process(List<String> messages) {
                if (!messages.isEmpty()) status(messages.get(messages.size() - 1));
            }

            @Override protected void done() {
                try {
                    QueryOutcome outcome = get();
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
                } catch (InterruptedException interrupted) {
                    Thread.currentThread().interrupt();
                    status("Execution interrupted.");
                } catch (ExecutionException failure) {
                    resultText.setText("Execution error: " + message(failure.getCause()));
                    status("Execution error: " + message(failure.getCause()));
                } finally {
                    queryRunning.set(false);
                    ConnectedDriver currentConnection = driverRef.get();
                    LoadPreparation currentInput = inputRef.get();
                    execute.setEnabled(currentConnection != null && currentInput != null
                            && serializedRef.get() != null
                            && isMaterialized(currentConnection, currentInput.graph().graph()));
                    busy(false);
                }
            }
        }.execute();
    }

    private void populateInvariants(List<SourceInvariant> invariants) {
        invariantRows.removeAll(); GridBagConstraints g = new GridBagConstraints(); g.gridx = 0; g.weightx = 1; g.fill = GridBagConstraints.HORIZONTAL;
        int row = 0; for (SourceInvariant invariant : invariants) { g.gridy = row++; invariantRows.add(invariantRow(invariant.name(), row == 1), g); }
        g.gridy = row; g.weighty = 1; g.fill = GridBagConstraints.BOTH; invariantRows.add(Box.createGlue(), g);
        invariantRows.revalidate(); invariantRows.repaint();
    }

    private JPanel invariantRow(String name, boolean checked) {
        JPanel row = panel(new BorderLayout(), EDITOR);
        row.setBorder(BorderFactory.createEmptyBorder(1, 4, 1, 4));
        JRadioButton choice = new JRadioButton(name, checked);
        choice.setBackground(EDITOR); choice.setForeground(TEXT); choice.setFocusPainted(false);
        choice.addActionListener(e -> selectInvariant(choice, name));
        row.add(choice, BorderLayout.CENTER);
        return row;
    }

    private void selectInvariant(JToggleButton selected, String name) {
        for (Component component : invariantRows.getComponents()) {
            JToggleButton box = choice(component);
            if (box != null) box.setSelected(box == selected);
        }
        if (!name.equals(invariantName.getText())) { invariantName.setText(name); clearCompilation(); }
        status("Selected invariant '" + name + "'. Next: 3. Generate Cypher.");
    }

    private static JToggleButton choice(Component c) {
        if (c instanceof JToggleButton box) return box;
        if (c instanceof Container container) for (Component child : container.getComponents()) { JToggleButton found = choice(child); if (found != null) return found; }
        return null;
    }

    private void populateResults(List<String> ids) { resultModel.setRowCount(0); for (int i = 0; i < ids.size(); i++) resultModel.addRow(new Object[]{i + 1, ids.get(i), "Violation"}); }
    private void filter(String value) { try { resultSorter.setRowFilter(value.isBlank() ? null : RowFilter.regexFilter("(?i)" + value)); } catch (java.util.regex.PatternSyntaxException ignored) { } }
    private void clearCompilation() { compilationRef.set(null); serializedRef.set(null); execute.setEnabled(false); cypher.setText(""); resultText.setText(""); resultModel.setRowCount(0); }
    private void clearLoaded() { inputRef.set(null); materializedRef.set(null); useEvaluationRef.set(null); translate.setEnabled(false); clearCompilation(); invariantRows.removeAll(); graph.setGraph(null); }
    private void status(String value) { statusText.setText(value); statusText.setCaretPosition(statusText.getDocument().getLength()); footerStatus.setText(value.lines().findFirst().orElse("")); }
    private void busy(boolean yes) { setCursor(Cursor.getPredefinedCursor(yes ? Cursor.WAIT_CURSOR : Cursor.DEFAULT_CURSOR)); }
    private String diagnostics(Result<?> r) { return r.diagnostics().stream().map(Object::toString).reduce((a, b) -> a + "\n" + b).orElse("Unknown error"); }
    private static long elapsedMillis(long startNanos) { return (System.nanoTime() - startNanos) / 1_000_000L; }

    private boolean isMaterialized(ConnectedDriver connection, GraphModel graphModel) {
        MaterializedGraph current = materializedRef.get();
        return current != null && current.connection() == connection && current.graph() == graphModel;
    }

    private String desktopCypher() {
        Serializer.Serialized serialized = serializedRef.get();
        FileCompilation compiled = compilationRef.get();
        if (serialized == null || compiled == null) return cypher.getText();
        return Neo4jBrowserScript.selfContained(serialized, compiled.graph().graph());
    }

    private void copyDesktopCypher() {
        try {
            String query = desktopCypher();
            if (query.isBlank()) { warn("There is no generated Cypher to copy."); return; }
            Toolkit.getDefaultToolkit().getSystemClipboard()
                    .setContents(new StringSelection(query), null);
            status("Copied a self-contained Cypher query. Generated parameters were inlined for Neo4j Desktop/Browser.");
        } catch (IllegalArgumentException failure) {
            warn("Cannot create a standalone query: " + message(failure));
        }
    }

    private void exportDesktopCypher() {
        try {
            export(desktopCypher(), "query.cypher", "cypher");
        } catch (IllegalArgumentException failure) {
            warn("Cannot export a standalone query: " + message(failure));
        }
    }

    private void export(String value, String name, String extension) {
        if (value.isBlank()) { warn("There is no content to export."); return; }
        JFileChooser chooser = new JFileChooser(); chooser.setSelectedFile(new java.io.File(name)); chooser.setFileFilter(new FileNameExtensionFilter(extension + " files", extension));
        if (chooser.showSaveDialog(this) == JFileChooser.APPROVE_OPTION) try { Files.writeString(chooser.getSelectedFile().toPath(), value); status("Exported " + chooser.getSelectedFile()); }
        catch (IOException ex) { JOptionPane.showMessageDialog(this, "Export failed: " + message(ex), "OCL2Cypher", JOptionPane.ERROR_MESSAGE); }
    }

    private JButton browse(JTextField target, String extension) {
        JButton b = button("Browse", false); b.addActionListener(e -> { JFileChooser chooser = new JFileChooser(); chooser.setAcceptAllFileFilterUsed(false); chooser.setFileFilter(new FileNameExtensionFilter(extension + " files", extension)); if (chooser.showOpenDialog(this) == JFileChooser.APPROVE_OPTION) target.setText(chooser.getSelectedFile().getAbsolutePath()); }); return b;
    }

    private static String message(Throwable t) { return t.getMessage() == null || t.getMessage().isBlank() ? t.getClass().getSimpleName() : t.getMessage(); }
    private void warn(String text) { JOptionPane.showMessageDialog(this, text, "OCL2Cypher", JOptionPane.WARNING_MESSAGE); }
    private static Set<String> difference(Set<String> left, Set<String> right) { Set<String> out = new TreeSet<>(left); out.removeAll(right); return out; }

    @Override public void dispose() { ConnectedDriver c = driverRef.getAndSet(null); if (c != null) c.driver().close(); super.dispose(); }
    private record LoadPreparation(ModelInputBundle input,
                                   GraphBuilder.GraphBuildArtifact graph,
                                   Path oclPath) { }
    private record ConnectedDriver(Driver driver, String database) { private ConnectedDriver { Objects.requireNonNull(driver); Objects.requireNonNull(database); } }
    private record MaterializedGraph(ConnectedDriver connection, GraphModel graph) { }
    private record GraphLoadOutcome(long elapsedMillis, boolean changed) { }
    private static final class WorkflowException extends RuntimeException {
        private WorkflowException(String message) { super(message); }
    }
    private record QueryOutcome(boolean success, List<String> violations, String report,
                                long totalMillis) {
        private QueryOutcome {
            violations = List.copyOf(violations);
        }
    }

}
