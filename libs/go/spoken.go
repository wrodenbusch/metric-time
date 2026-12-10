package emt

var (
	spokenOnes = [...]string{"zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
		"eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"}
	spokenTens = [...]string{"", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"}
)

// Spoken returns the spoken English form of a three-digit time, 0-999 millidays:
// 534 is "five thirty-four E M T". The first digit is said as a word, then the last two
// digits as a number; a final 00 is "hundred", 0n is "oh n", and the suffix is always
// said. It returns ErrRange outside 0-999.
func Spoken(millidays int) (string, error) {
	if millidays < 0 || millidays > 999 {
		return "", ErrRange
	}
	h, r := millidays/100, millidays%100
	var tail string
	switch {
	case r == 0:
		tail = "hundred"
	case r < 10:
		tail = "oh " + spokenOnes[r]
	case r < 20:
		tail = spokenOnes[r]
	case r%10 == 0:
		tail = spokenTens[r/10]
	default:
		tail = spokenTens[r/10] + "-" + spokenOnes[r%10]
	}
	return spokenOnes[h] + " " + tail + " E M T", nil
}

// Millidays returns the thousandths of the day elapsed, 0-999, truncated: the three
// digits of the time alone.
func (i Instant) Millidays() int { return int(i.ns / (NanosPerDay / 1000)) }

// Spoken returns the spoken English form of the instant's time of day, for example
// "five thirty-four E M T".
func (i Instant) Spoken() string {
	s, _ := Spoken(i.Millidays())
	return s
}
