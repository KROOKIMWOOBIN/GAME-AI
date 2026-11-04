package kr.krookim.davinci.ai;

import kr.krookim.davinci.engine.*;
import java.util.random.RandomGenerator;

/** A decision is a value, computed in a worker and applied on the owning thread. */
public record AiAction(Phase phase, TileColor color, GuessChoice guess, int position,
                       long penaltyId, boolean continueGuessing) {
    public static AiAction choose(PlayerView view, AiStrategy strategy, RandomGenerator random) {
        return switch (view.phase()) {
            case DRAW -> new AiAction(Phase.DRAW, strategy.chooseDraw(view, random), null, 0, 0, false);
            case GUESS -> new AiAction(Phase.GUESS, null, strategy.chooseGuess(view, random), 0, 0, false);
            case DECIDE -> new AiAction(Phase.DECIDE, null, null, 0, 0, strategy.shouldContinue(view));
            case PLACE -> new AiAction(Phase.PLACE, null, null, strategy.choosePlacement(view, random), 0, false);
            case PENALTY -> new AiAction(Phase.PENALTY, null, null, 0, strategy.choosePenalty(view, random), false);
            case FINISHED -> throw new IllegalStateException("이미 종료된 경기");
        };
    }
    public void apply(GameEngine engine) {
        switch (phase) {
            case DRAW -> engine.draw(color);
            case GUESS -> engine.guess(guess.tileId(), guess.value());
            case DECIDE -> { if (continueGuessing) engine.continueGuessing(); else engine.stop(); }
            case PLACE -> engine.place(position);
            case PENALTY -> engine.revealPenalty(penaltyId);
            case FINISHED -> throw new IllegalStateException("이미 종료된 경기");
        }
    }
}
