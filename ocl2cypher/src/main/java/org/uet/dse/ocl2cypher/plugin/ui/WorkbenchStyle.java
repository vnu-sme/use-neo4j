package org.uet.dse.ocl2cypher.plugin.ui;

import javax.swing.*;
import javax.swing.border.Border;
import java.awt.*;

/** Bảng màu và các hàm dựng thành phần Swing dùng chung cho giao diện OCL2Cypher. */
final class WorkbenchStyle {
    /** Lớp tiện ích chỉ chứa thành viên static, không tạo đối tượng trực tiếp. */
    private WorkbenchStyle() { }

    // Bảng màu theo giao diện Metal/DefaultMetalTheme (Steel) của USE.
    // Tham chiếu org.tzi.use.main.Main#initGUIdefaults / MyTheme khi cần đồng bộ giao diện.
    // new Color(đỏ, xanh lá, xanh dương) nhận mỗi kênh từ 0 đến 255.
    // Các thành phần tạo bên dưới lấy màu từ bảng này; sửa hằng màu để đổi kiểu dáng chung.
    static final Color WINDOW = new Color(204, 204, 204);      // Nền cửa sổ và nút thường (secondary3).
    static final Color SURFACE = new Color(204, 204, 204);     // Nền các khung nội dung.
    static final Color SURFACE_2 = new Color(238, 238, 238);   // Nền phụ: hàng xen kẽ, thanh trạng thái và cột số dòng.
    static final Color EDITOR = Color.WHITE;                   // Nền ô nhập, bảng và vùng vẽ đồ thị.
    static final Color BORDER = new Color(153, 153, 153);      // Viền khung và ô nhập (secondary2).
    static final Color DARK_BORDER = new Color(102, 102, 102); // Viền nút thường (secondary1).
    // Màu chữ chính và chữ phụ.
    static final Color TEXT = Color.BLACK;
    static final Color MUTED = new Color(102, 102, 102);
    static final Color ACCENT = new Color(102, 102, 153);      // Màu nhấn cho tiêu điểm và trạng thái hoạt động (primary1).
    static final Color ACCENT_FILL = new Color(153, 153, 204); // Nền nút thao tác chính (primary2).
    static final Color SELECTION = new Color(204, 204, 255);   // Nền vùng được chọn (primary3).
    // Màu trạng thái kết nối thành công và lỗi.
    static final Color OK = new Color(0, 128, 0);
    static final Color ERROR_COLOR = new Color(204, 0, 0);
    // Viền ô nhập kèm khoảng trống trong: trên/dưới 4, trái/phải 7 pixel.
    static final Border FIELD_BORDER = BorderFactory.createCompoundBorder(
            BorderFactory.createLineBorder(BORDER), BorderFactory.createEmptyBorder(4, 7, 4, 7));

    /** Tạo khung có tiêu đề bên trái, công cụ tùy chọn bên phải và nội dung ở giữa. */
    static JPanel card(String title, JComponent tools, JComponent content) {
        JPanel card = panel(new BorderLayout(), SURFACE); card.setBorder(BorderFactory.createLineBorder(BORDER));
        // card gồm head ở phía trên và body ở giữa; tools=null nghĩa là tiêu đề không có thanh công cụ.
        JPanel head = panel(new BorderLayout(), SURFACE); head.setBorder(BorderFactory.createEmptyBorder(5, 8, 5, 5));
        JLabel label = new JLabel(title); label.setForeground(TEXT); label.setFont(label.getFont().deriveFont(13f)); head.add(label, BorderLayout.WEST); if (tools != null) head.add(tools, BorderLayout.EAST);
        JPanel body = panel(new BorderLayout(), SURFACE); body.setBorder(BorderFactory.createEmptyBorder(0, 7, 7, 7)); body.add(content);
        card.add(head, BorderLayout.NORTH); card.add(body); return card;
    }

    /** Tạo JPanel với layout và màu nền chỉ định, dùng chung màu chữ chính. */
    // LayoutManager tính vị trí/kích thước thành phần con; không cần đặt tọa độ pixel cho từng nút.
    static JPanel panel(LayoutManager layout, Color color) { JPanel p = new JPanel(layout); p.setBackground(color); p.setForeground(TEXT); return p; }

    /** Tạo ô nhập văn bản theo kiểu dáng chung. */
    static JTextField field(String value) { JTextField f = new JTextField(value); styleField(f); return f; }

    /** Tạo ô nhập mật khẩu theo kiểu dáng chung. */
    static JPasswordField passwordField() { JPasswordField f = new JPasswordField(); styleField(f); return f; }

    /** Áp dụng màu nền/chữ, con trỏ nhập, vùng chọn và viền cho ô nhập. */
    // Background là nền, foreground là chữ, caret là con trỏ nhập; selection là màu khi bôi chọn.
    private static void styleField(JTextField f) { f.setBackground(EDITOR); f.setForeground(TEXT); f.setCaretColor(TEXT); f.setSelectionColor(SELECTION); f.setSelectedTextColor(TEXT); f.setBorder(FIELD_BORDER); }

    /** Tạo vùng văn bản dùng font đơn cách; color là màu chữ, editable cho phép chỉnh sửa. */
    // MONOSPACED dùng ký tự có độ rộng bằng nhau, thuận tiện đọc mã.
    // EmptyBorder tạo khoảng trống bên trong viền; thứ tự tham số là trên, trái, dưới, phải.
    static JTextArea area(boolean editable, Color color) { JTextArea a = new JTextArea(); a.setEditable(editable); a.setFont(new Font(Font.MONOSPACED, Font.PLAIN, 12)); a.setBackground(EDITOR); a.setForeground(color); a.setCaretColor(TEXT); a.setSelectionColor(SELECTION); a.setSelectedTextColor(TEXT); a.setBorder(BorderFactory.createEmptyBorder(6, 7, 6, 7)); return a; }

    /** Tạo nút; primary=true sử dụng màu nền và viền nhấn cho thao tác chính. */
    // Toán tử điều kiện primary ? A : B chọn A khi true, B khi false.
    // CompoundBorder kết hợp viền ngoài và khoảng trống trong, tạo đệm quanh chữ của nút.
    static JButton button(String text, boolean primary) { JButton b = new JButton(text); b.setFocusPainted(false); b.setForeground(TEXT); b.setBackground(primary ? ACCENT_FILL : WINDOW); b.setBorder(BorderFactory.createCompoundBorder(BorderFactory.createLineBorder(primary ? ACCENT : DARK_BORDER), BorderFactory.createEmptyBorder(5, 10, 5, 10))); return b; }




    /** Tạo nút công cụ gọn, có tooltip và kích thước theo nội dung chữ. */
    static JButton small(String text, String tooltip) {
        JButton b = button(text, false); b.setToolTipText(tooltip);
        b.setBorder(BorderFactory.createCompoundBorder(BorderFactory.createLineBorder(DARK_BORDER), BorderFactory.createEmptyBorder(3, 8, 3, 8)));
        return b;
    }

    /** Tạo nhãn chữ phụ cỡ nhỏ dùng cho trạng thái và tiêu đề trường nhập. */
    static JLabel smallLabel(String text) { JLabel l = new JLabel(text); l.setForeground(MUTED); l.setFont(l.getFont().deriveFont(11f)); return l; }

    /** Ghép nhãn phía trên với ô nhập phía dưới. */
    static JPanel labelled(String label, JComponent field) { JPanel p = panel(new BorderLayout(0, 3), SURFACE); p.add(smallLabel(label), BorderLayout.NORTH); p.add(field); return p; }

    /** Tạo ràng buộc lưới mặc định: giãn ngang, căn trái và có khoảng cách giữa các ô. */
    // fill=HORIZONTAL giãn thành phần theo chiều ngang ô; anchor=WEST căn trái khi còn khoảng trống.
    // Insets tạo khoảng cách bên ngoài thành phần, khác với phần đệm bên trong của EmptyBorder.
    static GridBagConstraints formGbc() { GridBagConstraints g = new GridBagConstraints(); g.fill = GridBagConstraints.HORIZONTAL; g.anchor = GridBagConstraints.WEST; g.insets = new Insets(3, 0, 3, 5); return g; }

    /** Thêm một hàng biểu mẫu: cột 0 là nhãn, cột 1 là ô nhập, cột 2 là nút tùy chọn. */
    static void addRow(JPanel p, GridBagConstraints g, int row, String label, JComponent field, JComponent extra) {
        // gridx/gridy là chỉ số cột/hàng từ 0; gridwidth là số cột thành phần chiếm.
        // weightx=1 cho ô nhập nhận chiều ngang dư; fill quyết định cách giãn trong ô.
        g.gridy = row; g.gridwidth = 1; g.gridx = 0; g.weightx = 0; p.add(smallLabel(label), g);
        // Không có nút extra thì ô nhập chiếm hai cột 1–2; có nút thì chỉ chiếm cột 1.
        g.gridx = 1; g.weightx = 1; g.gridwidth = extra == null ? 2 : 1; p.add(field, g);
        if (extra != null) { g.gridx = 2; g.weightx = 0; g.gridwidth = 1; p.add(extra, g); }
        // Khôi phục số cột chiếm để việc dùng lại đối tượng g cho hàng khác không bị ảnh hưởng.
        g.gridwidth = 1;
    }

    /** Bọc thành phần trong khung cuộn có viền và tốc độ cuộn dọc thống nhất. */
    // Viewport là vùng nhìn thấy của nội dung; thanh cuộn dịch phần nội dung nằm ngoài vùng này.
    static JScrollPane scroll(Component content) { JScrollPane p = new JScrollPane(content); p.setBorder(BorderFactory.createLineBorder(BORDER)); p.getViewport().setBackground(EDITOR); p.getVerticalScrollBar().setUnitIncrement(14); return p; }

    /** Tạo hai vùng có thanh phân cách; weight phân bổ phần kích thước tăng/giảm khi resize. */
    // HORIZONTAL_SPLIT: a bên trái, b bên phải; VERTICAL_SPLIT: a phía trên, b phía dưới.
    // setResizeWeight chỉ chia phần kích thước thay đổi; vị trí ban đầu dùng setDividerLocation.
    // DividerSize=6 là độ dày thanh kéo; continuousLayout=true cập nhật bố cục trong lúc kéo.
    static JSplitPane split(int orientation, Component a, Component b, double weight) { JSplitPane p = new JSplitPane(orientation, a, b); p.setResizeWeight(weight); p.setDividerSize(6); p.setContinuousLayout(true); p.setBorder(null); p.setBackground(WINDOW); return p; }

    /** Áp dụng màu bảng, màu vùng chọn, tiêu đề cột và chiều cao mỗi hàng. */
    // RowHeight=24 là chiều cao hàng theo đơn vị giao diện; selection áp dụng cho hàng đang chọn.
    static void styleTable(JTable t) { t.setBackground(EDITOR); t.setForeground(TEXT); t.setSelectionBackground(SELECTION); t.setSelectionForeground(TEXT); t.setGridColor(BORDER); t.setRowHeight(24); t.setShowVerticalLines(false); t.getTableHeader().setBackground(WINDOW); t.getTableHeader().setForeground(TEXT); }
}
