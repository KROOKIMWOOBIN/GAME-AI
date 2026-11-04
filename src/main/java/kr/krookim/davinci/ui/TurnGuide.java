package kr.krookim.davinci.ui;

import kr.krookim.davinci.engine.*;

/** Explains the next legal interaction using visible state only, without suggesting an answer. */
record TurnGuide(Stage stage, String title, String instruction) {
    enum Stage { DRAW, TARGET, VALUE, CONFIRM, DECIDE, PLACE, PENALTY, WAIT, FINISHED }

    static TurnGuide from(PlayerView view, Long target, Integer value) {
        if (view.phase() == Phase.FINISHED) return new TurnGuide(Stage.FINISHED, "경기 종료",
                "결과를 확인한 뒤 [새로운 추리 시작]을\n눌러 다시 도전할 수 있습니다.");
        if (!view.myTurn()) return new TurnGuide(Stage.WAIT, "지금은 AI 차례입니다",
                view.players().getFirst().eliminated()
                        ? "내 패가 모두 공개되어 관전 중입니다.\n남은 AI 경기는 자동으로 진행됩니다."
                        : view.players().get(view.current()).name() + "가 진행하고 있습니다.\n내 차례가 되면 노란 안내가 나타납니다.");
        return switch (view.phase()) {
            case DRAW -> new TurnGuide(Stage.DRAW, "1 · 중앙 타일 뽑기",
                    "중앙의 노란 버튼을 누르세요.\n남아 있는 색 중 하나를 고르면 됩니다.");
            case GUESS -> target == null
                    ? new TurnGuide(Stage.TARGET, "2 · 상대 타일 선택",
                        (view.held() == null ? "중앙이 비어 뽑기는 건너뜁니다.\n" : "")
                                + "위쪽 AI 패의 노란 테두리 안에서\n? 타일 하나를 누르세요.")
                    : value == null
                    ? new TurnGuide(Stage.VALUE, "3 · 숫자 또는 조커 선택",
                        "선택한 타일의 숫자를 추측하세요.\n아래 노란 박스에서 0~11 또는\n조커를 누르세요.")
                    : new TurnGuide(Stage.CONFIRM, "4 · 추측하기 누르기",
                        "선택한 타일과 숫자를 확인한 뒤\n노란 [추측하기] 버튼을 누르세요.");
            case DECIDE -> new TurnGuide(Stage.DECIDE, "5 · 계속할지 결정",
                    "정답입니다! 더 맞히려면 [계속 추측],\n차례를 마치려면 [멈추기]를 누르세요.");
            case PLACE -> new TurnGuide(Stage.PLACE, view.initialPlacement() ? "준비 · 조커 배치" : "6 · 내 패에 타일 놓기",
                    (view.initialPlacement() ? "조커를 놓을 위치를 고르세요.\n" : view.placementRevealed()
                            ? "오답이어서 뽑은 타일을 공개합니다.\n" : "뽑은 타일을 숨겨서 넣습니다.\n")
                            + "아래 내 패의 노란 [여기] 버튼을\n하나 누르면 배치됩니다.");
            case PENALTY -> new TurnGuide(Stage.PENALTY, "6 · 내 타일 하나 공개",
                    "중앙 타일이 없을 때 틀렸습니다.\n아래 내 패의 노란 테두리 안에서\n공개할 타일 하나를 누르세요.");
            case FINISHED -> throw new IllegalStateException();
        };
    }

    int step() {
        return switch (stage) {
            case DRAW -> 1;
            case TARGET -> 2;
            case VALUE -> 3;
            case CONFIRM -> 4;
            case DECIDE -> 5;
            case PLACE, PENALTY -> 6;
            default -> 0;
        };
    }
    boolean is(Stage expected) { return stage == expected; }
}
