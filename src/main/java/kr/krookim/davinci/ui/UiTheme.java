package kr.krookim.davinci.ui;

import javax.swing.*;
import javax.swing.border.*;
import java.awt.*;

final class UiTheme {
    static final Color BG = new Color(17, 23, 32), PANEL = new Color(25, 34, 46),
            TEXT = new Color(235, 238, 242), MUTED = new Color(156, 171, 187),
            GOLD = new Color(227, 185, 106), LINE = new Color(49, 63, 78),
            GUIDE_YELLOW = new Color(255, 216, 76), SELECTED = new Color(114, 191, 235);
    static final Font FONT = new Font("Malgun Gothic", Font.PLAIN, 14);
    private UiTheme() { }
    static JPanel panel(LayoutManager layout) { var p = new JPanel(layout); p.setBackground(PANEL); return p; }
    static Border cardBorder() { return new CompoundBorder(new LineBorder(LINE, 1, true), new EmptyBorder(13, 14, 13, 14)); }
    static void nextAction(JComponent component, boolean active) {
        component.putClientProperty("nextAction", active);
        if (active) component.setBorder(new CompoundBorder(new LineBorder(GUIDE_YELLOW, 3, true), new EmptyBorder(3, 4, 3, 4)));
    }
    static JLabel label(String text, int size, Color color) {
        var l = new JLabel(text); l.setFont(FONT.deriveFont((float) size)); l.setForeground(color); return l;
    }
    static JTextArea wrapped(String text) {
        var t = new JTextArea(text); t.setEditable(false); t.setLineWrap(true); t.setWrapStyleWord(true);
        t.setFont(FONT.deriveFont(13f)); t.setForeground(TEXT); t.setBackground(PANEL); t.setRows(2); return t;
    }
    static JButton button(String text, String name, Runnable action) {
        var b = new JButton(text); b.setName(name); b.setFont(FONT.deriveFont(13f)); b.setForeground(TEXT);
        b.setBackground(LINE); b.setOpaque(true); b.setFocusPainted(false);
        b.setBorder(new CompoundBorder(new LineBorder(new Color(64, 80, 97), 1, true), new EmptyBorder(6, 7, 6, 7)));
        b.setCursor(Cursor.getPredefinedCursor(Cursor.HAND_CURSOR)); b.addActionListener(e -> action.run()); return b;
    }
}
