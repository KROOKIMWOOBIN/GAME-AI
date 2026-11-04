package kr.krookim.davinci;

import kr.krookim.davinci.simulation.Benchmark;
import kr.krookim.davinci.ui.GameFrame;
import javax.swing.*;
import java.nio.file.Path;

public final class Main {
    private Main() { }
    public static void main(String[] args) throws Exception {
        if (args.length > 0) {
            switch (args[0]) {
                case "--benchmark" -> {
                    if (args.length != 3) throw new IllegalArgumentException("--benchmark <경기 수> <CSV 경로>");
                    Benchmark.run(Integer.parseInt(args[1]), Path.of(args[2]));
                }
                case "--smoke-test" -> {
                    if (args.length != 2) throw new IllegalArgumentException("--smoke-test <결과 경로>");
                    Benchmark.smoke(Path.of(args[1]));
                }
                default -> throw new IllegalArgumentException("알 수 없는 옵션: " + args[0]);
            }
            return;
        }
        SwingUtilities.invokeLater(() -> {
            Thread.setDefaultUncaughtExceptionHandler((thread, error) -> {
                error.printStackTrace();
                SwingUtilities.invokeLater(() -> JOptionPane.showMessageDialog(null,
                        "오류가 발생했습니다. 새 게임을 시작해 주세요.\n" + error.getMessage(), "실행 오류", JOptionPane.ERROR_MESSAGE));
            });
            new GameFrame().setVisible(true);
        });
    }
}
