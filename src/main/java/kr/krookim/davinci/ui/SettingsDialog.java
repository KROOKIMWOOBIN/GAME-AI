package kr.krookim.davinci.ui;

import kr.krookim.davinci.audio.*;
import javax.swing.*;
import javax.swing.border.EmptyBorder;
import java.awt.*;
import java.awt.event.*;
import static kr.krookim.davinci.ui.UiTheme.*;

final class SettingsDialog extends JDialog {
    SettingsDialog(JFrame owner, SoundManager sounds) {
        super(owner, "설정", true);
        setName("settingsDialog"); setDefaultCloseOperation(DISPOSE_ON_CLOSE);
        setSize(510, 410); setResizable(false); setLocationRelativeTo(owner);
        var body = panel(new BorderLayout(0, 22)); body.setBorder(new EmptyBorder(25, 28, 24, 28));
        setContentPane(body); body.add(label("사운드 설정", 23, GOLD), BorderLayout.NORTH);
        var controls = panel(new GridLayout(6, 1, 0, 7));
        var enabled = new JCheckBox("효과음 사용", sounds.settings().enabled()); enabled.setName("soundEnabled");
        enabled.setFont(FONT); enabled.setBackground(PANEL); enabled.setForeground(TEXT); enabled.setFocusPainted(false);
        controls.add(enabled);
        var amount = label("", 14, TEXT); amount.setName("volumeValue"); controls.add(amount);
        var volume = new JSlider(0, 100, sounds.settings().volume()); volume.setName("soundVolume");
        volume.setBackground(PANEL); volume.setForeground(TEXT); volume.setMajorTickSpacing(25); volume.setPaintTicks(true);
        volume.setToolTipText("효과음 음량 0~100"); controls.add(volume);
        var preview = button("효과음 미리 듣기", "soundPreview", sounds::preview); controls.add(preview);
        var state = label("", 12, MUTED); state.setName("audioStatus"); controls.add(state);
        controls.add(label("창을 닫으면 저장되고 다음 실행에도 적용됩니다.", 12, MUTED));
        body.add(controls, BorderLayout.CENTER);
        var done = button("확인", "settingsDone", this::dispose); body.add(done, BorderLayout.SOUTH);
        getRootPane().setDefaultButton(done);
        Runnable refresh = () -> {
            amount.setText("효과음 음량   " + volume.getValue() + "%");
            volume.setEnabled(enabled.isSelected());
            preview.setEnabled(enabled.isSelected() && volume.getValue() > 0);
            state.setText(!enabled.isSelected() ? "효과음이 꺼져 있습니다." : volume.getValue() == 0 ? "음량이 0입니다."
                    : sounds.available() ? "버튼을 눌러 현재 음량을 확인하세요." : "소리 출력 장치를 확인하고 다시 미리 듣기를 눌러 주세요.");
        };
        Runnable apply = () -> { sounds.setSettings(new AudioSettings(enabled.isSelected(), volume.getValue())); refresh.run(); };
        enabled.addActionListener(e -> apply.run()); volume.addChangeListener(e -> apply.run()); refresh.run();
        var watcher = new Timer(200, e -> refresh.run());
        addWindowListener(new WindowAdapter() {
            @Override public void windowOpened(WindowEvent e) { watcher.start(); }
            @Override public void windowClosed(WindowEvent e) { watcher.stop(); sounds.persist(); }
        });
        getRootPane().getInputMap(JComponent.WHEN_IN_FOCUSED_WINDOW).put(KeyStroke.getKeyStroke("ESCAPE"), "close");
        getRootPane().getActionMap().put("close", new AbstractAction() {
            @Override public void actionPerformed(ActionEvent e) { dispose(); }
        });
    }
}
