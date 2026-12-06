package strategy

import "fmt"

type Goal string

const (
	GoalCashBack Goal = "cash_back"
	GoalTravel   Goal = "travel"
)

// TravelFocus is the travel follow-up question: what the member mostly books.
type TravelFocus string

const (
	TravelFlights TravelFocus = "flights"
	TravelHotels  TravelFocus = "hotels"
	TravelBoth    TravelFocus = "both"
)

type Code string

// Strategy codes for the client's ladder spec. S01–S09 belonged to the retired
// score/fee/travel-scope matrix; they are never reused with a new meaning, so a
// stored legacy code can always be recognised and re-derived.
const (
	S10 Code = "S10" // Beginner > Cash back
	S11 Code = "S11" // Beginner > Travel > Flights
	S12 Code = "S12" // Beginner > Travel > Hotels
	S13 Code = "S13" // Beginner > Travel > Both
	S14 Code = "S14" // Cash back
	S15 Code = "S15" // Travel > Flights
	S16 Code = "S16" // Travel > Hotels
	S17 Code = "S17" // Travel > Both
)

// Codes lists every current strategy in display order.
var Codes = []Code{S10, S11, S12, S13, S14, S15, S16, S17}

// Profile holds the factoring answers that choose a ladder. Spending amounts
// are deliberately absent: apart from housing (which only adds Bilt Blue), the
// amount a member spends never changes which cards are suggested.
type Profile struct {
	Beginner    bool
	Goal        Goal
	TravelFocus TravelFocus
}

// Select maps the factoring answers to one ladder.
func Select(profile Profile) (Code, error) {
	switch profile.Goal {
	case GoalCashBack:
		if profile.Beginner {
			return S10, nil
		}
		return S14, nil
	case GoalTravel:
		focus := profile.TravelFocus
		if focus == "" {
			// A travel goal without the follow-up (answers saved before the
			// flights/hotels question existed) gets the combined ladder.
			focus = TravelBoth
		}
		switch focus {
		case TravelFlights:
			if profile.Beginner {
				return S11, nil
			}
			return S15, nil
		case TravelHotels:
			if profile.Beginner {
				return S12, nil
			}
			return S16, nil
		case TravelBoth:
			if profile.Beginner {
				return S13, nil
			}
			return S17, nil
		}
		return "", fmt.Errorf("unknown travel focus %q", profile.TravelFocus)
	}
	return "", fmt.Errorf("unknown rewards goal %q", profile.Goal)
}

// IsBeginner reports the credit-stage answer. The questionnaire's "building"
// tier is the beginner stage; fair, good and excellent are established credit.
func IsBeginner(creditTier string) bool { return creditTier == "building" }

// SelectFromQuestionnaire translates stored questionnaire values into a ladder.
// The legacy "hybrid" goal counts as travel when the member gave any travel
// answer and as cash back otherwise; the legacy travel scope never picks a
// flights or hotels ladder because it answered a different question.
func SelectFromQuestionnaire(creditTier, rewardsGoal, travelFocus, travelScope string) (Code, error) {
	switch creditTier {
	case "building", "fair", "good", "excellent":
	default:
		return "", fmt.Errorf("unknown credit tier %q", creditTier)
	}
	goal := Goal(rewardsGoal)
	if rewardsGoal == "hybrid" {
		goal = GoalTravel
		if travelFocus == "" && (travelScope == "none" || travelScope == "") {
			goal = GoalCashBack
		}
	}
	return Select(Profile{Beginner: IsBeginner(creditTier), Goal: goal, TravelFocus: TravelFocus(travelFocus)})
}
