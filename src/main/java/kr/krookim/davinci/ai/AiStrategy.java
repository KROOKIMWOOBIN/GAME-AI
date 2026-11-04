package kr.krookim.davinci.ai;

import kr.krookim.davinci.engine.*;
import java.util.random.RandomGenerator;

/** Strategies deliberately have no GameEngine reference or access to other players' views. */
public interface AiStrategy {
    GuessChoice chooseGuess(PlayerView view, RandomGenerator random);
    boolean shouldContinue(PlayerView view);

    default TileColor chooseDraw(PlayerView view, RandomGenerator random) {
        return random.nextInt(view.blackRemaining() + view.whiteRemaining()) < view.blackRemaining()
                ? TileColor.BLACK : TileColor.WHITE;
    }

    default int choosePlacement(PlayerView view, RandomGenerator random) {
        return view.legalPositions().get(random.nextInt(view.legalPositions().size()));
    }

    default long choosePenalty(PlayerView view, RandomGenerator random) {
        var hidden = view.players().get(view.viewer()).tiles().stream().filter(t -> !t.revealed()).toList();
        return hidden.get(random.nextInt(hidden.size())).id();
    }
}
