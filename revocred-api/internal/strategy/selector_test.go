package strategy

import (
	"fmt"
	"testing"
)

func TestSelectCoversEveryLadder(t *testing.T) {
	cases := []struct {
		name    string
		profile Profile
		want    Code
	}{
		{"beginner cash back", Profile{Beginner: true, Goal: GoalCashBack}, S10},
		{"beginner travel flights", Profile{Beginner: true, Goal: GoalTravel, TravelFocus: TravelFlights}, S11},
		{"beginner travel hotels", Profile{Beginner: true, Goal: GoalTravel, TravelFocus: TravelHotels}, S12},
		{"beginner travel both", Profile{Beginner: true, Goal: GoalTravel, TravelFocus: TravelBoth}, S13},
		{"cash back", Profile{Goal: GoalCashBack}, S14},
		{"travel flights", Profile{Goal: GoalTravel, TravelFocus: TravelFlights}, S15},
		{"travel hotels", Profile{Goal: GoalTravel, TravelFocus: TravelHotels}, S16},
		{"travel both", Profile{Goal: GoalTravel, TravelFocus: TravelBoth}, S17},
		// The travel follow-up is irrelevant to cash back.
		{"beginner cash back ignores travel focus", Profile{Beginner: true, Goal: GoalCashBack, TravelFocus: TravelHotels}, S10},
		{"cash back ignores travel focus", Profile{Goal: GoalCashBack, TravelFocus: TravelFlights}, S14},
		// Answers saved before the follow-up existed get the combined ladder.
		{"beginner travel without focus", Profile{Beginner: true, Goal: GoalTravel}, S13},
		{"travel without focus", Profile{Goal: GoalTravel}, S17},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			got, err := Select(tc.profile)
			if err != nil {
				t.Fatalf("Select(%+v) error: %v", tc.profile, err)
			}
			if got != tc.want {
				t.Fatalf("Select(%+v) = %q, want %q", tc.profile, got, tc.want)
			}
		})
	}
}

func TestSelectRejectsUnknownAnswers(t *testing.T) {
	if _, err := Select(Profile{Goal: "hybrid"}); err == nil {
		t.Fatal("unknown goal must error")
	}
	if _, err := Select(Profile{Goal: GoalTravel, TravelFocus: "cruises"}); err == nil {
		t.Fatal("unknown travel focus must error")
	}
}

func TestSelectFromQuestionnaire(t *testing.T) {
	cases := []struct {
		name, tier, goal, focus, scope string
		want                           Code
	}{
		{"building is the beginner stage", "building", "cash_back", "", "none", S10},
		{"fair is established", "fair", "cash_back", "", "none", S14},
		{"good is established", "good", "travel", "flights", "both", S15},
		{"excellent is established", "excellent", "travel", "hotels", "both", S16},
		{"beginner flights", "building", "travel", "flights", "both", S11},
		{"beginner hotels", "building", "travel", "hotels", "both", S12},
		{"beginner both", "building", "travel", "both", "both", S13},
		{"established both", "good", "travel", "both", "both", S17},
		{"legacy travel scope never picks flights or hotels", "good", "travel", "", "domestic", S17},
		{"legacy hybrid with travel is travel", "fair", "hybrid", "", "international", S17},
		{"legacy hybrid without travel is cash back", "building", "hybrid", "", "none", S10},
		{"hybrid with a focus is travel", "good", "hybrid", "hotels", "none", S16},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			got, err := SelectFromQuestionnaire(tc.tier, tc.goal, tc.focus, tc.scope)
			if err != nil {
				t.Fatalf("error: %v", err)
			}
			if got != tc.want {
				t.Fatalf("SelectFromQuestionnaire(%q, %q, %q, %q) = %q, want %q", tc.tier, tc.goal, tc.focus, tc.scope, got, tc.want)
			}
		})
	}
	if _, err := SelectFromQuestionnaire("platinum", "travel", "both", "both"); err == nil {
		t.Fatal("unknown credit tier must error")
	}
}

func TestSelectFullAnswerGridAlwaysReturnsALadder(t *testing.T) {
	seen := map[Code]bool{}
	for _, tier := range []string{"building", "fair", "good", "excellent"} {
		for _, goal := range []string{"cash_back", "travel", "hybrid"} {
			for _, focus := range []string{"", "flights", "hotels", "both"} {
				for _, scope := range []string{"none", "domestic", "international", "both"} {
					code, err := SelectFromQuestionnaire(tier, goal, focus, scope)
					if err != nil {
						t.Fatalf("%s/%s/%s/%s: %v", tier, goal, focus, scope, err)
					}
					if _, ok := DefinitionFor(code); !ok {
						t.Fatalf("%s/%s/%s/%s returned unknown code %q", tier, goal, focus, scope, code)
					}
					seen[code] = true
				}
			}
		}
	}
	for _, code := range Codes {
		if !seen[code] {
			t.Errorf("ladder %s is unreachable from the questionnaire", code)
		}
	}
}

func ExampleSelect() {
	code, err := Select(Profile{Beginner: true, Goal: GoalTravel, TravelFocus: TravelBoth})
	fmt.Println(code, err, Ladder(code, nil))
	// Output: S13 <nil> [Freedom Rise Freedom Flex Double Cash Sapphire Reserve Strata Premier]
}
