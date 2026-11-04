package kr.krookim.davinci.engine;

public enum TileColor {
    BLACK("검정"), WHITE("흰색");

    private final String label;
    TileColor(String label) { this.label = label; }
    public String label() { return label; }
}
