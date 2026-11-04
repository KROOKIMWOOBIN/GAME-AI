package kr.krookim.davinci.ai;

public enum Personality {
    AGGRESSIVE("공격형", 4), BALANCED("균형형", 2), CAUTIOUS("신중형", 1);
    private final String label;
    private final int threshold;
    Personality(String label, int threshold) { this.label = label; this.threshold = threshold; }
    public String label() { return label; }
    public int threshold() { return threshold; }
}
