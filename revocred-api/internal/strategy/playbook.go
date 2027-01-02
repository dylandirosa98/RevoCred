package strategy

import (
	"fmt"
	"strings"
	"unicode"
)

// Preferences are the saved questionnaire answers the ladder needs beyond its
// code. HousingCents is the monthly rent or mortgage; it is the only spending
// amount that changes the plan.
type Preferences struct {
	CreditTier   string
	Goal         Goal
	TravelFocus  TravelFocus
	HousingCents int64
}

// HousingThresholdCents is the client's "$1 or more in housing" rule.
const HousingThresholdCents = 100

// IncludesBilt reports whether the housing rule adds Bilt Blue.
func IncludesBilt(prefs *Preferences) bool {
	return prefs != nil && prefs.HousingCents >= HousingThresholdCents
}

// Spacing rule from the client's spec: at least 4 months between card 1 and
// card 2, then at least 6 months before every later card.
const (
	FirstGapMonths = 4
	LaterGapMonths = 6
)

// GapMonths is the minimum wait before the card at a 1-based ladder position.
func GapMonths(position int) int {
	switch {
	case position <= 1:
		return 0
	case position == 2:
		return FirstGapMonths
	default:
		return LaterGapMonths
	}
}

type PlaybookStep struct {
	CardID                  string `json:"card_id,omitempty"`
	CompletedRecommendation bool   `json:"completed_recommendation,omitempty"`
	CompletedOrder          int    `json:"completed_order,omitempty"`
	Name                    string `json:"name"`
	Use                     string `json:"use"`
	Status                  string `json:"status"`
	Note                    string `json:"note,omitempty"`
	CoveredBy               string `json:"covered_by,omitempty"`
	Timing                  string `json:"timing,omitempty"`
	TimingNote              string `json:"timing_note,omitempty"`
	// Position is the card's 1-based place in the ladder; 0 for a step that is
	// not part of the ladder (a completed recommendation from elsewhere).
	Position int `json:"position,omitempty"`
	// MinMonthsAfterPrevious is the spacing rule for this position.
	MinMonthsAfterPrevious int `json:"min_months_after_previous,omitempty"`
	// AfterCard names the card the wait is counted from.
	AfterCard string `json:"after_card,omitempty"`
	// EarliestMonth is the planning month counted from the next application
	// (the next card is month 0). Nil for cards that need no application.
	EarliestMonth *int `json:"earliest_month,omitempty"`
	// AddedFor explains a step the questionnaire added, e.g. "housing".
	AddedFor string `json:"added_for,omitempty"`
}

// PreStep is a non-card action before the first card, such as opening a bank
// account. It never counts as a card application.
type PreStep struct {
	Name   string `json:"name"`
	Action string `json:"action"`
	Note   string `json:"note"`
	// Status is "first" until the ladder's first card is held, then "past".
	Status string `json:"status"`
}

type UnusedCard struct {
	Name   string `json:"name"`
	Action string `json:"action"`
	Note   string `json:"note"`
}

type Alternative struct {
	Code   Code   `json:"code"`
	Title  string `json:"title"`
	Reason string `json:"reason"`
}

type Playbook struct {
	Code         Code           `json:"code,omitempty"`
	Title        string         `json:"title,omitempty"`
	UserType     string         `json:"user_type,omitempty"`
	Goal         string         `json:"goal,omitempty"`
	FeeLevel     string         `json:"fee_level,omitempty"`
	TravelScope  string         `json:"travel_scope,omitempty"`
	Ecosystem    string         `json:"ecosystem,omitempty"`
	PreStep      *PreStep       `json:"pre_step,omitempty"`
	NextCard     string         `json:"next_card,omitempty"`
	Steps        []PlaybookStep `json:"steps"`
	Unused       []UnusedCard   `json:"unused_cards"`
	Alternatives []Alternative  `json:"alternatives"`
	// CategoryGuide is the client's best-card-per-category table. Reference
	// only: it never changes the ladder.
	CategoryGuide []CategoryPick `json:"category_guide,omitempty"`
}

var cardUse = map[string]string{
	"Freedom Rise":      "Starter card to build Chase credit history.",
	"Freedom Flex":      "Rotating quarterly categories and dining.",
	"Freedom Unlimited": "Everyday catch-all in the Chase ecosystem.",
	"Double Cash":       "Flat cash back on every purchase.",
	"Strata":            "No-fee Citi points on groceries, gas and dining.",
	"Strata Premier":    "Citi travel points on flights, hotels, dining, groceries and gas.",
	"Sapphire Reserve":  "Premium Chase travel card for flights and hotels.",
	BiltBlue:            "Earn points on rent or mortgage paid through Bilt, with no transaction fee.",
}

var titles = map[Code]string{
	S10: "Beginner cash back",
	S11: "Beginner travel: flights",
	S12: "Beginner travel: hotels",
	S13: "Beginner travel: flights and hotels",
	S14: "Cash back",
	S15: "Travel: flights",
	S16: "Travel: hotels",
	S17: "Travel: flights and hotels",
}

// Title is the display name of a strategy code.
func Title(code Code) string { return titles[code] }

// Ladder returns the card application order for a strategy and the member's
// answers: the spec's ladder plus Bilt Blue at the end when housing is $1+.
func Ladder(code Code, prefs *Preferences) []string {
	definition, ok := DefinitionFor(code)
	if !ok {
		return nil
	}
	cards := append([]string{}, definition.Cards...)
	if IncludesBilt(prefs) {
		cards = append(cards, BiltBlue)
	}
	return cards
}

func Build(code string, walletNames []string, prefs *Preferences) Playbook {
	definition, ok := DefinitionFor(Code(code))
	if !ok {
		return Playbook{Steps: []PlaybookStep{}, Unused: []UnusedCard{}, Alternatives: []Alternative{}}
	}
	owned := make([]string, 0, len(walletNames))
	owned = append(owned, walletNames...)
	cards := Ladder(definition.Code, prefs)
	playbook := Playbook{
		Code:          definition.Code,
		Title:         titles[definition.Code],
		UserType:      definition.UserType,
		Goal:          definition.Goal,
		FeeLevel:      definition.AnnualFeeLevel,
		TravelScope:   definition.TravelScope,
		Ecosystem:     definition.Ecosystem,
		Steps:         make([]PlaybookStep, 0, len(cards)),
		Unused:        []UnusedCard{},
		Alternatives:  alternativesFor(definition),
		CategoryGuide: CategoryTable(),
	}
	foundNext := false
	usedKeys := map[string]bool{}
	for index, name := range cards {
		step := PlaybookStep{Name: name, Use: cardUse[name], Status: "later", Position: index + 1, MinMonthsAfterPrevious: GapMonths(index + 1)}
		if name == BiltBlue {
			step.AddedFor = "housing"
			step.Note = "Added because you pay rent or a mortgage."
		}
		if match, substitute := matchWallet(name, owned); match != "" {
			step.Status = "have"
			step.CoveredBy = match
			usedKeys[normalize(match)] = true
			if substitute {
				step.Note = "Keep your " + match + "; it covers the " + name + " role in this strategy."
			}
		} else if !foundNext {
			step.Status = "next"
			playbook.NextCard = name
			foundNext = true
		}
		playbook.Steps = append(playbook.Steps, step)
	}
	if definition.PreStep != "" {
		playbook.PreStep = preStepFor(definition, playbook.Steps)
	}
	for _, held := range owned {
		if held == "" {
			continue
		}
		if usedKeys[normalize(held)] {
			continue
		}
		playbook.Unused = append(playbook.Unused, UnusedCard{
			Name:   held,
			Action: "avoid_for_this_strategy",
			Note:   "Keep it if you like. Your plan uses other cards first.",
		})
	}
	Schedule(&playbook)
	return playbook
}

func preStepFor(definition Definition, steps []PlaybookStep) *PreStep {
	pre := &PreStep{
		Name:   definition.PreStep,
		Action: "Open a Chase checking account first",
		Note:   "This is a bank account, not a credit card. Chase says holding at least $250 in a Chase checking or savings account can improve approval odds for Freedom Rise. Skip it if you already bank with Chase.",
		Status: "first",
	}
	if len(steps) > 0 && steps[0].Status == "have" {
		pre.Status = "past"
	}
	return pre
}

// RefreshPreStep keeps the pre-step consistent after later passes change
// which ladder cards are held.
func RefreshPreStep(playbook *Playbook) {
	if playbook.PreStep == nil {
		return
	}
	playbook.PreStep.Status = "first"
	for _, step := range playbook.Steps {
		if step.Position == 1 && step.Status == "have" {
			playbook.PreStep.Status = "past"
		}
	}
}

// Schedule turns the ladder into an application timeline using the client's
// spacing rule. Covered and unavailable cards never advance the clock. We do
// not collect opening dates or inquiry history, so the timeline is counted
// from the member's next application, not from calendar dates.
func Schedule(playbook *Playbook) {
	lastHeld := ""
	lastPlanned := ""
	month := 0
	// A card from later in the plan also counts as an application to wait after.
	laterHeld := ""
	for _, step := range playbook.Steps {
		if step.Status == "have" && step.Position > 0 {
			laterHeld = firstNonEmpty(step.CoveredBy, step.Name)
		}
	}
	for i := range playbook.Steps {
		step := &playbook.Steps[i]
		step.AfterCard = ""
		step.EarliestMonth = nil
		if step.Position > 0 {
			step.MinMonthsAfterPrevious = GapMonths(step.Position)
		}
		switch step.Status {
		case "have":
			step.Timing = "Already covered"
			if step.CompletedRecommendation {
				step.Timing = "Done"
			}
			step.TimingNote = "No new application needed."
			if step.Position > 0 {
				lastHeld = firstNonEmpty(step.CoveredBy, step.Name)
			}
		case "unavailable":
			step.Timing = "Do not apply now"
			step.TimingNote = "Reassess after your profile or spending changes; no reliable wait estimate."
		case "next":
			zero := 0
			step.EarliestMonth = &zero
			month = 0
			wait := step.MinMonthsAfterPrevious
			if step.Position > 0 && lastHeld == "" && laterHeld != "" {
				lastHeld = laterHeld
				wait = max(wait, FirstGapMonths)
			}
			if wait == 0 || lastHeld == "" {
				step.Timing = "Apply first"
				step.TimingNote = "Card 1 of your plan. RevoCred does not see your past applications, so check those, the issuer’s rules and your budget before you apply."
				if playbook.PreStep != nil && playbook.PreStep.Status == "first" {
					step.TimingNote = "Open your Chase checking account first, then apply. RevoCred does not see your past applications, so check those, the issuer’s rules and your budget before you apply."
				}
			} else {
				step.AfterCard = lastHeld
				step.Timing = fmt.Sprintf("Apply %d+ months after opening %s", wait, lastHeld)
				step.TimingNote = fmt.Sprintf("Your plan spaces cards at least %d months apart between card 1 and card 2, and at least %d months apart after that. If you opened %s %d or more months ago, you can apply now. RevoCred does not know when you opened it, so check the date yourself.", FirstGapMonths, LaterGapMonths, lastHeld, wait)
			}
			lastPlanned = step.Name
		case "later":
			wait := step.MinMonthsAfterPrevious
			if wait == 0 {
				wait = FirstGapMonths
			}
			month += wait
			earliest := month
			step.EarliestMonth = &earliest
			step.AfterCard = firstNonEmpty(lastPlanned, lastHeld)
			if step.AfterCard == "" {
				step.Timing = fmt.Sprintf("Month %d or later", month)
			} else {
				step.Timing = fmt.Sprintf("Month %d: %d+ months after %s", month, wait, step.AfterCard)
			}
			step.TimingNote = "An estimate, counted from your next application. Check the issuer’s rules again before you apply."
			lastPlanned = step.Name
		}
	}
}

func alternativesFor(current Definition) []Alternative {
	out := make([]Alternative, 0, 2)
	for _, code := range nearby(current.Code) {
		definition, ok := DefinitionFor(code)
		if !ok || code == current.Code {
			continue
		}
		out = append(out, Alternative{Code: code, Title: titles[code], Reason: alternativeReason(current, definition)})
		if len(out) == 2 {
			break
		}
	}
	return out
}

func nearby(code Code) []Code {
	switch code {
	case S10:
		return []Code{S13, S14}
	case S11:
		return []Code{S13, S12}
	case S12:
		return []Code{S13, S11}
	case S13:
		return []Code{S11, S12}
	case S14:
		return []Code{S17, S10}
	case S15:
		return []Code{S17, S16}
	case S16:
		return []Code{S17, S15}
	case S17:
		return []Code{S15, S16}
	default:
		return nil
	}
}

func alternativeReason(current, other Definition) string {
	if current.UserType != other.UserType {
		if other.UserType == "Beginner" {
			return "The beginner version of this ladder."
		}
		return "The established-credit version of this ladder."
	}
	if current.Goal != other.Goal {
		return "Same credit stage with a different rewards goal."
	}
	if current.TravelScope != other.TravelScope {
		return "Same credit stage with a different travel focus."
	}
	return "A nearby ladder you can switch to later."
}

func matchWallet(target string, held []string) (string, bool) {
	want := family(target)
	for _, name := range held {
		if family(name) == want && want != "" {
			return name, normalize(name) != normalize(target)
		}
	}
	return "", false
}

func family(name string) string {
	key := normalize(name)
	switch {
	case ownBrand(key, "savor", "capitalone"):
		return "savor"
	case ownBrand(key, "quicksilver", "capitalone"):
		return "quicksilver"
	case strings.Contains(key, "freedomrise") || key == "rise":
		return "freedomrise"
	case strings.Contains(key, "freedomflex") || key == "flex":
		return "freedomflex"
	case strings.Contains(key, "freedomunlimited") || key == "unlimited":
		return "freedomunlimited"
	case strings.Contains(key, "sapphirepreferred") || key == "csp":
		return "sapphirepreferred"
	case strings.Contains(key, "sapphirereserve") || key == "csr":
		return "sapphirereserve"
	case strings.Contains(key, "venturex"):
		return "venturex"
	case amexMetal(key, "platinum"):
		return "platinum"
	case amexMetal(key, "gold"):
		return "gold"
	case strings.Contains(key, "doublecash"):
		return "doublecash"
	case strings.Contains(key, "strataelite"):
		return "strataelite"
	// Strata Premier ($95 travel card) and Strata ($0) are different products;
	// one must never cover the other's ladder role.
	case strings.Contains(key, "stratapremier"):
		return "stratapremier"
	case ownBrand(key, "strata", "citi"):
		return "strata"
	// Any current Bilt card already routes rent or mortgage through Bilt.
	case strings.Contains(key, "bilt"):
		return "bilt"
	default:
		return key
	}
}

// ownBrand reports whether a normalized name starts with a product word, with or
// without its own bank in front. "Union Bank Strata" is not Citi's Strata.
func ownBrand(key, product, bank string) bool {
	key = strings.TrimPrefix(key, "the")
	return strings.HasPrefix(strings.TrimPrefix(key, bank), product)
}

// amexMetal reports whether a normalized name is American Express's own Gold or
// Platinum card. Many banks sell a "Gold" or "Platinum" card, and Amex's Delta
// cards use the same words, so the word alone proves nothing.
func amexMetal(key, metal string) bool {
	if !strings.Contains(key, metal) || strings.Contains(key, "delta") {
		return false
	}
	if strings.Contains(key, "americanexpress") {
		return true
	}
	rest := strings.TrimPrefix(key, "the")
	rest = strings.TrimPrefix(rest, "business")
	return rest == metal || rest == metal+"card"
}

// familyIssuers names the bank behind each product family whose short name
// other banks also use.
var familyIssuers = map[string][]string{
	"platinum": {"american express", "amex"}, "gold": {"american express", "amex"},
	"freedomrise": {"chase"}, "freedomflex": {"chase"}, "freedomunlimited": {"chase"},
	"savor": {"capital one"}, "quicksilver": {"capital one"}, "strata": {"citi"},
}

// HeldName is the name to plan with for a card someone owns. A card that only
// shares its short name with a plan card, such as Capital One's "Platinum", is
// told apart by its bank so that it never covers the other bank's role.
func HeldName(issuer, name string) string {
	issuers, shared := familyIssuers[family(name)]
	bank := strings.ToLower(strings.TrimSpace(issuer))
	if !shared || bank == "" {
		return name
	}
	for _, want := range issuers {
		if strings.Contains(bank, want) {
			return name
		}
	}
	return strings.TrimSpace(issuer) + " " + name
}

func normalize(value string) string {
	var b strings.Builder
	for _, r := range strings.ToLower(value) {
		if unicode.IsLetter(r) || unicode.IsDigit(r) {
			b.WriteRune(r)
		}
	}
	return strings.TrimPrefix(strings.TrimPrefix(strings.TrimPrefix(b.String(), "amex"), "chase"), "citi")
}

func firstNonEmpty(values ...string) string {
	for _, value := range values {
		if strings.TrimSpace(value) != "" {
			return value
		}
	}
	return ""
}

// Family reports the product family for roadmap deduplication. Savor for
// Students covers the SavorOne family role; they must never occupy two roles.
func Family(name string) string { return family(name) }
