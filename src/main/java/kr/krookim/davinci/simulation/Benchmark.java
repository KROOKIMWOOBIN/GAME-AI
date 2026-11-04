package kr.krookim.davinci.simulation;

import kr.krookim.davinci.ai.*;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;

public final class Benchmark {
    public static final long BASE_SEED = 20261104L;
    private Benchmark() { }

    public static void run(int games, Path output) throws IOException {
        if (games < 1 || games > 100_000) throw new IllegalArgumentException("경기 수는 1~100000입니다.");
        // Warm both deduction and baseline code paths before timing the recorded games.
        for (int i = 0; i < 40; i++) GameRunner.play(-1000L - i,
                List.of(new DeductionAi(Personality.AGGRESSIVE), new DeductionAi(Personality.BALANCED),
                        new DeductionAi(Personality.CAUTIOUS), new RandomAi()));
        var csv = new StringBuilder("personality,game,seed,seat,winner,won,attempts,hits,guess_nanos,decisions,baseline_attempts,baseline_hits,baseline_guess_nanos,baseline_decisions,turns\n");
        for (var personality : Personality.values()) {
            int wins = 0, attempts = 0, hits = 0;
            long elapsed = 0;
            for (int game = 0; game < games; game++) {
                int seat = game % 4;
                long seed = BASE_SEED + game;
                var strategies = new ArrayList<AiStrategy>();
                for (int p = 0; p < 4; p++) strategies.add(p == seat ? new DeductionAi(personality) : new RandomAi());
                var r = GameRunner.play(seed, strategies);
                int ba = 0, bh = 0, bd = 0;
                long bn = 0;
                for (int p = 0; p < 4; p++) if (p != seat) {
                    ba += r.attempts()[p]; bh += r.hits()[p]; bn += r.guessNanos()[p]; bd += r.decisions()[p];
                }
                boolean won = r.winner() == seat;
                if (won) wins++;
                attempts += r.attempts()[seat]; hits += r.hits()[seat]; elapsed += r.guessNanos()[seat];
                csv.append(String.format(Locale.ROOT, "%s,%d,%d,%d,%d,%s,%d,%d,%d,%d,%d,%d,%d,%d,%d%n",
                        personality.name(), game, seed, seat, r.winner(), won, r.attempts()[seat], r.hits()[seat],
                        r.guessNanos()[seat], r.decisions()[seat], ba, bh, bn, bd, r.turns()));
            }
            System.out.printf(Locale.ROOT, "%s: games=%d wins=%d (%.2f%%) accuracy=%.2f%% guess_ms=%.4f%n",
                    personality.name(), games, wins, 100.0 * wins / games, 100.0 * hits / attempts, elapsed / 1_000_000.0 / attempts);
        }
        if (output.toAbsolutePath().getParent() != null) Files.createDirectories(output.toAbsolutePath().getParent());
        Files.writeString(output, csv.toString(), StandardCharsets.UTF_8);
    }

    public static void smoke(Path output) throws IOException {
        var text = new StringBuilder("Bundled runtime smoke test\njava=" + System.getProperty("java.version")
                + "\njava.home=" + System.getProperty("java.home") + "\nos=" + System.getProperty("os.name")
                + "\nnative.encoding=" + System.getProperty("native.encoding") + "\n");
        for (int i = 0; i < 20; i++) {
            var r = GameRunner.play(BASE_SEED + i, List.of(new DeductionAi(Personality.BALANCED),
                    new DeductionAi(Personality.AGGRESSIVE), new DeductionAi(Personality.BALANCED),
                    new DeductionAi(Personality.CAUTIOUS)));
            text.append("game=").append(i).append(" winner=").append(r.winner()).append(" turns=").append(r.turns()).append('\n');
        }
        text.append("PASS: 20 completed games\n");
        Files.writeString(output, text, StandardCharsets.UTF_8);
    }
}
