package main

import "testing"

func TestRequest(t *testing.T) {
	// 2026@346.534 is 1 796 906 937 600 000 000 ns after the Unix epoch.
	for line, want := range map[string]string{
		"format\tstamp\t3\t1796906937600000000":        "2026@346.534",
		"parse\t2026@346.534":                          "1796906937600000000",
		"fields\t1796906937600000000":                  "2026 346 46137600000000 3 49 3 0 1 61384",
		"words\tquarter\t1796906937600000000":          "the 11th Thursday of Q4 2026",
		"words\tdisplay\t1796906937600000000":          "Thursday · week 50 · Q4",
		"parse_words\tthe 11th Thursday of Fall 2026":  "2026 346",
		"duration\tcd\t0\t1728000000000":               "2cd",
		"durationwords\tauto\tshort\t0\t1800000000000": "2 centi",
		"durationwords\tcd\tformal\t0\t1728000000000":  "2 centidays",
		"parsedurationwords\t1 deciday":                "8640000000000",
		"words\tmoon\t1796906937600000000":             "moon 13, day 11, 2026",
		"spoken\t534":                                  "five thirty-four E M T",
	} {
		if got, err := request(line); err != nil || got != want {
			t.Errorf("request(%q) = %q, %v; want %q", line, got, err, want)
		}
	}
	for _, bad := range []string{"words\tbogus\t0", "parse_words\tthe 11st Thursday of Q4 2026", "nonsense"} {
		if _, err := request(bad); err == nil {
			t.Errorf("request(%q) succeeded", bad)
		}
	}
}
