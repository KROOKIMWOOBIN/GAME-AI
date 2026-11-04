package kr.krookim.davinci.ai;

import kr.krookim.davinci.engine.PlayerView;
import java.util.*;
import java.util.random.RandomGenerator;

public final class DeductionAi implements AiStrategy {
    private final Personality personality;
    private final CandidateSolver solver = new CandidateSolver();
    public DeductionAi(Personality personality) { this.personality = Objects.requireNonNull(personality); }

    @Override public GuessChoice chooseGuess(PlayerView view, RandomGenerator random) {
        var domains = solver.candidates(view);
        int bestSize = domains.values().stream().mapToInt(Set::size).min().orElseThrow();
        long bestHidden = Long.MAX_VALUE;
        var targets = new ArrayList<Long>();
        for (var p : view.players()) if (p.index() != view.viewer() && !p.eliminated()) {
            for (var tile : p.tiles()) {
                var d = domains.get(tile.id());
                if (d == null || d.size() != bestSize) continue;
                if (p.hiddenCount() < bestHidden) { bestHidden = p.hiddenCount(); targets.clear(); }
                if (p.hiddenCount() == bestHidden) targets.add(tile.id());
            }
        }
        long id = targets.get(random.nextInt(targets.size()));
        var values = new ArrayList<>(domains.get(id));
        return new GuessChoice(id, values.get(random.nextInt(values.size())));
    }

    @Override public boolean shouldContinue(PlayerView view) {
        return solver.candidates(view).values().stream().mapToInt(Set::size).min().orElse(Integer.MAX_VALUE)
                <= personality.threshold();
    }
}
