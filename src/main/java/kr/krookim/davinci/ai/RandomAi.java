package kr.krookim.davinci.ai;

import kr.krookim.davinci.engine.PlayerView;
import java.util.*;
import java.util.random.RandomGenerator;

/** Baseline: known-value/failed-guess exclusion only, no ordering deduction, stops after a hit. */
public final class RandomAi implements AiStrategy {
    private final CandidateSolver solver = new CandidateSolver();
    @Override public GuessChoice chooseGuess(PlayerView view, RandomGenerator random) {
        var domains = solver.basicCandidates(view);
        var ids = new ArrayList<>(domains.keySet());
        long id = ids.get(random.nextInt(ids.size()));
        var values = new ArrayList<>(domains.get(id));
        return new GuessChoice(id, values.get(random.nextInt(values.size())));
    }
    @Override public boolean shouldContinue(PlayerView view) { return false; }
}
