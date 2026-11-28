package org.uet.dse.ocl2cypher.plugin.ui;

import javax.swing.*;
import javax.swing.border.Border;
import java.awt.*;

/** Shared palette and widget construction. */
final class WorkbenchStyle {
    private WorkbenchStyle() { }

    // Palette of USE's GUI: Metal look and feel with DefaultMetalTheme ("Steel"),
    // see org.tzi.use.main.Main#initGUIdefaults / MyTheme.
    static final Color WINDOW = new Color(204, 204, 204);      // secondary3: window/control background
    static final Color SURFACE = new Color(204, 204, 204);     // panels inside the window
    static final Color SURFACE_2 = new Color(238, 238, 238);   // alternating rows, footer, gutters
    static final Color EDITOR = Color.WHITE;                   // text areas, tables, diagram canvas
    static final Color BORDER = new Color(153, 153, 153);      // secondary2
    static final Color DARK_BORDER = new Color(102, 102, 102); // secondary1: button outlines
    static final Color TEXT = Color.BLACK;
    static final Color MUTED = new Color(102, 102, 102);
    static final Color ACCENT = new Color(102, 102, 153);      // primary1: focus/active marks
    static final Color ACCENT_FILL = new Color(153, 153, 204); // primary2: primary buttons
    static final Color SELECTION = new Color(204, 204, 255);   // primary3: selections
    static final Color OK = new Color(0, 128, 0);
    static final Color ERROR_COLOR = new Color(204, 0, 0);
    static final Border FIELD_BORDER = BorderFactory.createCompoundBorder(
            BorderFactory.createLineBorder(BORDER), BorderFactory.createEmptyBorder(4, 7, 4, 7));

    static JPanel card(String title, JComponent tools, JComponent content) {
        JPanel card = panel(new BorderLayout(), SURFACE); card.setBorder(BorderFactory.createLineBorder(BORDER));
        JPanel head = panel(new BorderLayout(), SURFACE); head.setBorder(BorderFactory.createEmptyBorder(5, 8, 5, 5));
        JLabel label = new JLabel(title); label.setForeground(TEXT); label.setFont(label.getFont().deriveFont(13f)); head.add(label, BorderLayout.WEST); if (tools != null) head.add(tools, BorderLayout.EAST);
        JPanel body = panel(new BorderLayout(), SURFACE); body.setBorder(BorderFactory.createEmptyBorder(0, 7, 7, 7)); body.add(content);
        card.add(head, BorderLayout.NORTH); card.add(body); return card;
    }

    static JPanel panel(LayoutManager layout, Color color) { JPanel p = new JPanel(layout); p.setBackground(color); p.setForeground(TEXT); return p; }

    static JTextField field(String value) { JTextField f = new JTextField(value); styleField(f); return f; }

    static JPasswordField passwordField() { JPasswordField f = new JPasswordField(); styleField(f); return f; }

    private static void styleField(JTextField f) { f.setBackground(EDITOR); f.setForeground(TEXT); f.setCaretColor(TEXT); f.setSelectionColor(SELECTION); f.setSelectedTextColor(TEXT); f.setBorder(FIELD_BORDER); }

    static JTextArea area(boolean editable, Color color) { JTextArea a = new JTextArea(); a.setEditable(editable); a.setFont(new Font(Font.MONOSPACED, Font.PLAIN, 12)); a.setBackground(EDITOR); a.setForeground(color); a.setCaretColor(TEXT); a.setSelectionColor(SELECTION); a.setSelectedTextColor(TEXT); a.setBorder(BorderFactory.createEmptyBorder(6, 7, 6, 7)); return a; }

    static JButton button(String text, boolean primary) { JButton b = new JButton(text); b.setFocusPainted(false); b.setForeground(TEXT); b.setBackground(primary ? ACCENT_FILL : WINDOW); b.setBorder(BorderFactory.createCompoundBorder(BorderFactory.createLineBorder(primary ? ACCENT : DARK_BORDER), BorderFactory.createEmptyBorder(5, 10, 5, 10))); return b; }




    /** Compact tool button whose size follows its text (never clipped). */
    static JButton small(String text, String tooltip) {
        JButton b = button(text, false); b.setToolTipText(tooltip);
        b.setBorder(BorderFactory.createCompoundBorder(BorderFactory.createLineBorder(DARK_BORDER), BorderFactory.createEmptyBorder(3, 8, 3, 8)));
        return b;
    }

    static JLabel smallLabel(String text) { JLabel l = new JLabel(text); l.setForeground(MUTED); l.setFont(l.getFont().deriveFont(11f)); return l; }

    static JPanel labelled(String label, JComponent field) { JPanel p = panel(new BorderLayout(0, 3), SURFACE); p.add(smallLabel(label), BorderLayout.NORTH); p.add(field); return p; }

    static GridBagConstraints formGbc() { GridBagConstraints g = new GridBagConstraints(); g.fill = GridBagConstraints.HORIZONTAL; g.anchor = GridBagConstraints.WEST; g.insets = new Insets(3, 0, 3, 5); return g; }

    static void addRow(JPanel p, GridBagConstraints g, int row, String label, JComponent field, JComponent extra) {
        g.gridy = row; g.gridwidth = 1; g.gridx = 0; g.weightx = 0; p.add(smallLabel(label), g);
        g.gridx = 1; g.weightx = 1; g.gridwidth = extra == null ? 2 : 1; p.add(field, g);
        if (extra != null) { g.gridx = 2; g.weightx = 0; g.gridwidth = 1; p.add(extra, g); }
        g.gridwidth = 1;
    }

    static JScrollPane scroll(Component content) { JScrollPane p = new JScrollPane(content); p.setBorder(BorderFactory.createLineBorder(BORDER)); p.getViewport().setBackground(EDITOR); p.getVerticalScrollBar().setUnitIncrement(14); return p; }

    static JSplitPane split(int orientation, Component a, Component b, double weight) { JSplitPane p = new JSplitPane(orientation, a, b); p.setResizeWeight(weight); p.setDividerSize(6); p.setContinuousLayout(true); p.setBorder(null); p.setBackground(WINDOW); return p; }

    static void styleTable(JTable t) { t.setBackground(EDITOR); t.setForeground(TEXT); t.setSelectionBackground(SELECTION); t.setSelectionForeground(TEXT); t.setGridColor(BORDER); t.setRowHeight(24); t.setShowVerticalLines(false); t.getTableHeader().setBackground(WINDOW); t.getTableHeader().setForeground(TEXT); }
}
