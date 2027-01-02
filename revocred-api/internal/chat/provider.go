package chat

import (
	"context"
	"fmt"
	"regexp"
	"sort"
	"strings"

	"github.com/revocred/revocred-api/internal/domain"
	"github.com/revocred/revocred-api/internal/purchaseguide"
	"github.com/revocred/revocred-api/internal/strategy"
)

type Context struct {
	SessionID       string
	Catalog         []domain.CatalogCard
	Wallet          []domain.WalletCard
	Recommendations *domain.RecommendationResult
	Profile         *domain.Profile
	Questionnaire   *domain.RecommendationInput
	Metrics         domain.WalletMetrics
	Playbook        *strategy.Playbook
	// History is the recent conversation, oldest first, so follow-up questions
	// can refer back to earlier answers.
	History []Turn
}

type Turn struct {
	Role    string
	Content string
}

// maxHistoryTurns bounds how much of the conversation is resent each time.
const maxHistoryTurns = 8

type Provider interface {
	Mode() string
	Reply(ctx context.Context, prompt string, groundedContext Context) (Reply, error)
}

type DeterministicProvider struct{}

func NewDeterministicProvider() DeterministicProvider { return DeterministicProvider{} }

func (DeterministicProvider) Mode() string { return "deterministic" }

func (DeterministicProvider) Reply(_ context.Context, prompt string, groundedContext Context) (Reply, error) {
	if NeedsSupport(prompt) {
		return supportReply(), nil
	}
	normalized := strings.ToLower(prompt)
	facts := Snapshot(groundedContext)
	finish := func(blocks []Block) (Reply, error) {
		blocks = append([]Block{{Type: "note", Text: "Basic answer — this comes straight from your plan, without AI."}}, blocks...)
		return Reply{Basic: true, Blocks: blocks, Text: RenderText(blocks)}, nil
	}
	if creditScorePattern.MatchString(normalized) {
		return finish([]Block{
			{Type: "paragraph", Text: "Three things help a credit score most:"},
			{Type: "bullets", Items: []string{
				"Pay every bill on time. Autopay for at least the minimum helps.",
				"Keep balances low. Under 30% of each limit is good, under 10% is better.",
				"Keep your oldest cards open and leave months between applications.",
			}},
			{Type: "note", Text: "Only the card issuer decides who is approved. RevoCred does not see your credit score."},
		})
	}
	if strings.Contains(normalized, "score") {
		if len(facts.Wallet) == 0 {
			return finish([]Block{{Type: "paragraph", Text: "You have no wallet score yet. Add the cards you own on the Cards page first."}})
		}
		return finish([]Block{{Type: "paragraph", Text: fmt.Sprintf("Your wallet score is %d out of 100. It shows how well your cards cover everyday spending. It is not your credit score. Tap Wallet score on Home to see what raises it.", facts.WalletScore)}})
	}
	if strings.Contains(normalized, "total annual") || strings.Contains(normalized, "fees") &&
		(strings.Contains(normalized, "wallet") || strings.Contains(normalized, "my cards") || strings.Contains(normalized, "my total")) {
		total := 0
		unknown := false
		for _, w := range groundedContext.Wallet {
			if w.Status == "active" && w.Card != nil {
				if w.Card.TermsUnknown {
					unknown = true
				} else {
					total += w.Card.AnnualFeeCents
				}
			}
		}
		text := fmt.Sprintf("The cards in your wallet cost %s a year in annual fees.", wholeDollars(total))
		if unknown {
			text += " Cards added without their terms are not counted."
		}
		return finish([]Block{{Type: "paragraph", Text: text}})
	}
	if strings.Contains(normalized, "strategy") || strings.Contains(normalized, "playbook") || strings.Contains(normalized, "roadmap") {
		if facts.Strategy != nil {
			items := []string{}
			if pre := facts.Strategy.BeforeFirst; pre != nil && pre.Status == "first" {
				items = append(items, pre.Action+". "+pre.Note)
			}
			for _, step := range facts.Strategy.Roadmap {
				item := step.Card + ": " + step.Status + "."
				if step.Timing != "" {
					item += " " + step.Timing + "."
				}
				items = append(items, strings.TrimSpace(item+" "+step.Use+" "+step.Note))
			}
			blocks := []Block{{Type: "heading", Text: facts.Strategy.Title}, {Type: "bullets", Items: items}}
			if facts.Strategy.Spacing != "" {
				blocks = append(blocks, Block{Type: "note", Text: spacingNote})
			}
			return finish(blocks)
		}
	}
	if entry := matchCard(normalized, facts); entry != nil {
		name, _ := entry["name"].(string)
		items := []string{}
		// Catalog cards list their fee and rates among their details.
		if benefits, ok := entry["benefits"].([]string); ok {
			items = append(items, benefits...)
		}
		if len(items) < 2 {
			items = append(feeAndRates(entry), items...)
		}
		if len(items) > 0 {
			return finish([]Block{{Type: "heading", Text: name}, {Type: "bullets", Items: items}, {Type: "note", Text: "Terms can change, so check with the issuer before you rely on them."}})
		}
	}
	asksNext := strings.Contains(normalized, "recommend") || strings.Contains(normalized, "next") || strings.Contains(normalized, "apply")
	if asksNext && groundedContext.Playbook != nil && groundedContext.Playbook.NextCard != "" {
		pb := groundedContext.Playbook
		blocks := []Block{{Type: "heading", Text: "Your next card: " + pb.NextCard}}
		if reasons := LadderReasons(*pb); len(reasons) > 0 {
			for i := range reasons {
				reasons[i] = strings.Replace(reasons[i], "the member pays", "you pay", 1)
			}
			blocks = append(blocks, Block{Type: "bullets", Items: reasons})
		}
		if pb.PreStep != nil && pb.PreStep.Status == "first" {
			blocks = append(blocks, Block{Type: "paragraph", Text: pb.PreStep.Action + ". " + pb.PreStep.Note})
		}
		blocks = append(blocks, Block{Type: "note", Text: spacingNote + " Check the issuer's rules before you apply."})
		return finish(blocks)
	}
	if asksNext && groundedContext.Recommendations != nil && len(groundedContext.Recommendations.Items) > 0 {
		item := groundedContext.Recommendations.Items[0]
		blocks := []Block{{Type: "heading", Text: "A card that could help you: " + item.CardName}}
		if len(item.Reasons) > 0 {
			bullets := make([]string, 0, len(item.Reasons))
			for _, reason := range item.Reasons {
				bullets = append(bullets, reason)
			}
			blocks = append(blocks, Block{Type: "bullets", Items: bullets})
		}
		blocks = append(blocks, Block{Type: "chart", Chart: &Chart{
			Title: "What it adds per year",
			Unit:  "usd",
			Note:  "An estimate for a normal year, after the annual fee. Welcome offers and credits are left out.",
			Bars:  []Bar{{Label: item.CardName, Value: float64(item.OngoingEstimate) / 100, Caption: "per year"}},
		}})
		blocks = append(blocks, Block{Type: "note", Text: "Check the issuer's rules and current terms before you apply."})
		return finish(blocks)
	}

	if category := basicCategory(normalized, facts); category != "" {
		if answer := bestCardAnswer(category, groundedContext.Wallet); answer != nil {
			return finish(answer)
		}
		if len(facts.Wallet) == 0 {
			return finish([]Block{{Type: "paragraph", Text: "You have no cards in your wallet yet. Add the cards you own on the Cards page, and REVO can tell you which one to use. Your plan shows which card to get first."}})
		}
	}

	blocks := []Block{{Type: "paragraph", Text: "Without AI, REVO can tell you which of your cards to use for a purchase, what a card offers, what you pay in annual fees, your wallet score and the next card in your plan. Try “Which card for groceries?”"}}
	if len(facts.MonthlySpend) > 0 {
		blocks = append(blocks, Block{Type: "chart", Chart: &Chart{
			Title: "Your monthly spending",
			Unit:  "usd",
			Note:  "What you entered in your questionnaire.",
			Bars:  spendBars(facts),
		}})
	}
	blocks = append(blocks, Block{Type: "note", Text: estimateNotice})
	return finish(blocks)
}

// Questions about the person's credit, which the wallet score is not.
var creditScorePattern = regexp.MustCompile(`\b(?:credit (?:score|rating|history)|fico|vantage ?score|get(?:ting)? approved|be approved|approval odds|(?:improve|build|raise|fix|hurt) my credit)\b`)

// spacingNote is ladderSpacing in the words a member reads.
const spacingNote = "Leave at least 4 months between card 1 and card 2, and at least 6 months before each card after that."

func wholeDollars(cents int) string {
	if cents%100 == 0 {
		return fmt.Sprintf("$%d", cents/100)
	}
	return fmt.Sprintf("$%.2f", float64(cents)/100)
}

// feeAndRates describes a card whose details do not already say this, such as
// one the member typed in.
func feeAndRates(entry map[string]any) []string {
	items := []string{}
	if fee, ok := entry["annual_fee_usd"].(float64); ok {
		items = append(items, fmt.Sprintf("$%.0f annual fee", fee))
	}
	rates, _ := entry["reward_rates"].(map[string]float64)
	keys := make([]string, 0, len(rates))
	for key := range rates {
		keys = append(keys, key)
	}
	sort.Slice(keys, func(i, j int) bool {
		if (keys[i] == "other") != (keys[j] == "other") {
			return keys[j] == "other"
		}
		return keys[i] < keys[j]
	})
	unit := "x points"
	if rewards, _ := entry["rewards_type"].(string); rewards == "cash_back" {
		unit = "% cash back"
	}
	for _, key := range keys {
		label := strings.ToLower(titleCase(key))
		if key == "other" {
			label = "everything else"
			if len(keys) == 1 {
				label = "everything"
			}
		}
		items = append(items, fmt.Sprintf("%g%s on %s", rates[key], unit, label))
	}
	return items
}

// purchaseNames are the categories whose own name does not fit in a sentence.
var purchaseNames = map[string]string{"general-purchases": "everything else", "phone-and-internet": "phone and internet bills"}

// bestCardAnswer names the card to use, from the same guide Home shows.
func bestCardAnswer(category string, wallet []domain.WalletCard) []Block {
	settings := purchaseguide.DefaultOptions()
	id, name := strings.ReplaceAll(strings.ReplaceAll(category, "_", "-"), " ", "-"), strings.ReplaceAll(category, "_", " ")
	switch id {
	case "flights":
		id, name, settings.TravelMode = "travel", "flights booked with the airline", "flights-direct"
	case "hotels":
		id, name, settings.TravelMode = "travel", "hotels booked with the hotel", "hotels-direct"
	case "other":
		id = "general-purchases"
	}
	if plain, ok := purchaseNames[id]; ok {
		name = plain
	}
	for _, guide := range purchaseguide.Build(wallet, settings) {
		if guide.ID != id {
			continue
		}
		options := guide.Options
		if len(options) == 0 {
			options = guide.FallbackOptions
		}
		if len(options) == 0 {
			return []Block{{Type: "paragraph", Text: "None of the cards in your wallet has a known rate for " + name + ". Add the cards you own on the Cards page, then ask again."}}
		}
		best := options[0]
		use := best.CardName
		if guide.Tied && best.EarnLabel == options[1].EarnLabel {
			use += " or " + options[1].CardName
		}
		blocks := []Block{{Type: "heading", Text: "Use " + use + " for " + name}}
		text := best.EarnLabel + "."
		if best.BaseRate {
			text += " None of your cards earns extra here, so this is the one with the best everyday rate."
		}
		blocks = append(blocks, Block{Type: "paragraph", Text: strings.Join(append([]string{text}, best.Conditions...), " ")})
		others := []string{}
		for _, option := range options[1:min(len(options), 4)] {
			others = append(others, option.CardName+": "+option.EarnLabel)
		}
		if len(others) > 0 {
			blocks = append(blocks, Block{Type: "paragraph", Text: "Your other cards:"}, Block{Type: "bullets", Items: others})
		}
		return append(blocks, Block{Type: "note", Text: "One point counts as one cent. Check current terms with the issuer."})
	}
	return nil
}

func spendBars(facts snapshot) []Bar {
	bars := []Bar{}
	for category, cents := range facts.MonthlySpend {
		if cents <= 0 {
			continue
		}
		bars = append(bars, Bar{Label: titleCase(category), Value: float64(cents) / 100, Caption: "per month"})
	}
	sort.Slice(bars, func(i, j int) bool { return bars[i].Value > bars[j].Value })
	return capBars(Chart{Bars: bars}).Bars
}

// cardNameNoise lists words too common in card names to identify a card on
// their own: issuers, networks, spending categories and marketing words.
var cardNameNoise = map[string]bool{
	"card": true, "credit": true, "rewards": true, "reward": true, "travel": true, "cash": true, "back": true,
	"plus": true, "everyday": true, "business": true, "signature": true, "visa": true, "mastercard": true,
	"world": true, "elite": true, "bank": true, "american": true, "express": true, "capital": true, "chase": true,
	"citi": true, "discover": true, "wells": true, "fargo": true, "america": true, "dining": true, "groceries": true,
	"grocery": true, "hotel": true, "hotels": true, "airline": true, "airlines": true, "miles": true, "points": true,
	"gold": true, "platinum": true, "reserve": true, "preferred": true, "premium": true, "amex": true,
	"with": true, "from": true, "your": true, "card's": true,
}

// matchCard finds the wallet or catalog card a question names. A full-name
// mention wins; otherwise the card with the most distinctive name words
// matched wins, wallet cards first on ties. Generic words never match alone.
func matchCard(normalized string, facts snapshot) map[string]any {
	words := questionWords(normalized)
	var best map[string]any
	bestScore := 0
	for _, entry := range append(append([]map[string]any{}, facts.Wallet...), facts.Catalog...) {
		name, _ := entry["name"].(string)
		lower := strings.ToLower(strings.TrimSpace(name))
		if lower == "" {
			continue
		}
		score := 0
		if strings.Contains(normalized, lower) {
			score = 100
		}
		for _, word := range strings.Fields(lower) {
			if len(word) >= 4 && !cardNameNoise[word] && words[word] {
				score++
			}
		}
		if score > bestScore {
			best, bestScore = entry, score
		}
	}
	return best
}

// categoryWords maps everyday words to the spending category they mean.
var categoryWords = []struct {
	category string
	words    []string
}{
	{"dining", []string{"dining", "restaurant", "restaurants", "takeout", "food", "eat", "eating", "dinner", "lunch", "breakfast", "coffee"}},
	{"groceries", []string{"groceries", "grocery", "supermarket", "supermarkets"}},
	{"gas", []string{"gas", "gasoline", "fuel"}},
	{"flights", []string{"flight", "flights", "airfare", "airline", "airlines", "plane"}},
	{"hotels", []string{"hotel", "hotels"}},
	{"travel", []string{"travel", "traveling", "trip", "trips", "vacation"}},
	{"rent", []string{"rent", "mortgage"}},
}

// basicCategory finds the spending category a question names. Whole words only:
// "Las Vegas" is not about gas.
func basicCategory(normalized string, f snapshot) string {
	words := questionWords(normalized)
	for _, entry := range categoryWords {
		for _, word := range entry.words {
			if words[word] {
				return entry.category
			}
		}
	}
	for _, guide := range f.PurchaseGuide {
		category := strings.ToLower(guide.Category)
		all := category != ""
		for word := range questionWords(category) {
			all = all && words[word]
		}
		if all {
			return category
		}
	}
	return ""
}

func questionWords(normalized string) map[string]bool {
	words := map[string]bool{}
	for _, word := range strings.FieldsFunc(normalized, func(r rune) bool {
		return !(r >= 'a' && r <= 'z' || r >= '0' && r <= '9' || r == '\'')
	}) {
		words[word] = true
	}
	return words
}
