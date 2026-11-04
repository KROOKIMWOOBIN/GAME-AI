package kr.krookim.davinci.simulation;

import kr.krookim.davinci.ai.*;
import kr.krookim.davinci.engine.*;
import java.util.*;

public final class GameRunner {
    private GameRunner() { }
    public record Result(int winner, int actions, int turns, int[] attempts, int[] hits,
                         long[] guessNanos, int[] decisions) { }

    public static Result play(long seed, List<AiStrategy> strategies) {
        if (strategies.size() != 4) throw new IllegalArgumentException("전략은 4개가 필요합니다.");
        var engine = new GameEngine(seed);
        Random[] randoms = new Random[4];
        for (int i = 0; i < 4; i++) randoms[i] = new Random(seed ^ (0x9E3779B97F4A7C15L * (i + 1)));
        int[] attempts = new int[4], hits = new int[4], decisions = new int[4];
        long[] nanos = new long[4];
        int actions = 0;
        while (true) {
            var state = engine.viewFor(0);
            if (state.phase() == Phase.FINISHED)
                return new Result(state.winner(), actions, state.turn(), attempts, hits, nanos, decisions);
            if (++actions > 2000) throw new IllegalStateException("경기가 진행되지 않습니다. seed=" + seed);
            int p = state.current();
            var view = engine.viewFor(p);
            long start = System.nanoTime();
            var action = AiAction.choose(view, strategies.get(p), randoms[p]);
            long duration = System.nanoTime() - start;
            if (view.phase() == Phase.GUESS) {
                attempts[p]++;
                nanos[p] += duration;
                decisions[p]++;
            }
            action.apply(engine);
            if (view.phase() == Phase.GUESS && engine.viewFor(p).history().getLast().correct()) hits[p]++;
        }
    }
}
