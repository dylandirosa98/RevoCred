package strategy

// Definition is one application ladder from the client's strategy spec. Cards
// are in application order. PreStep is a non-card action (a bank account) that
// comes before the first card; it is never a card, a "next card" or an
// application that starts the spacing clock.
type Definition struct {
	Code           Code
	UserType       string
	Goal           string
	AnnualFeeLevel string
	TravelScope    string
	Ecosystem      string
	PreStep        string
	Cards          []string
}

// ChaseChecking is the beginner ladders' pre-step. It is a bank account, not a
// credit card.
const ChaseChecking = "Chase checking account"

// BiltBlue is added to every ladder when the member pays any housing.
const BiltBlue = "Bilt Blue"

var definitions = map[Code]Definition{
	S10: {Code: S10, UserType: "Beginner", Goal: "Cash back", AnnualFeeLevel: "None", Ecosystem: "Chase + Citi", PreStep: ChaseChecking,
		Cards: []string{"Freedom Rise", "Freedom Flex", "Strata"}},
	S11: {Code: S11, UserType: "Beginner", Goal: "Travel", AnnualFeeLevel: "Moderate", TravelScope: "Flights", Ecosystem: "Chase + Citi", PreStep: ChaseChecking,
		Cards: []string{"Freedom Rise", "Double Cash", "Strata Premier"}},
	S12: {Code: S12, UserType: "Beginner", Goal: "Travel", AnnualFeeLevel: "Premium", TravelScope: "Hotels", Ecosystem: "Chase", PreStep: ChaseChecking,
		Cards: []string{"Freedom Rise", "Freedom Flex", "Sapphire Reserve"}},
	S13: {Code: S13, UserType: "Beginner", Goal: "Travel", AnnualFeeLevel: "Premium", TravelScope: "Flights and hotels", Ecosystem: "Chase + Citi", PreStep: ChaseChecking,
		Cards: []string{"Freedom Rise", "Freedom Flex", "Double Cash", "Sapphire Reserve", "Strata Premier"}},
	S14: {Code: S14, UserType: "Established credit", Goal: "Cash back", AnnualFeeLevel: "None", Ecosystem: "Citi + Chase",
		Cards: []string{"Double Cash", "Freedom Flex", "Strata"}},
	S15: {Code: S15, UserType: "Established credit", Goal: "Travel", AnnualFeeLevel: "Moderate", TravelScope: "Flights", Ecosystem: "Citi",
		Cards: []string{"Double Cash", "Strata Premier"}},
	S16: {Code: S16, UserType: "Established credit", Goal: "Travel", AnnualFeeLevel: "Premium", TravelScope: "Hotels", Ecosystem: "Chase",
		Cards: []string{"Freedom Unlimited", "Freedom Flex", "Sapphire Reserve"}},
	S17: {Code: S17, UserType: "Established credit", Goal: "Travel", AnnualFeeLevel: "Premium", TravelScope: "Flights and hotels", Ecosystem: "Citi + Chase",
		Cards: []string{"Double Cash", "Freedom Flex", "Strata Premier", "Sapphire Reserve"}},
}

func DefinitionFor(code Code) (Definition, bool) {
	definition, ok := definitions[code]
	return definition, ok
}

// CategoryPick is one row of the client's "best card per spending category"
// table. It is reference guidance for where each card shines; it never changes
// the application ladder.
type CategoryPick struct {
	Category string   `json:"category"`
	Label    string   `json:"label"`
	Cards    []string `json:"cards"`
}

// categoryTable mirrors the client's table column by column, in its order.
// "Discover" is the catalog's Discover it Cash Back; "Amex Plat" is Platinum;
// "Strata Card" is the no-fee Citi Strata. The rows from online_shopping on are
// his 2027-01-01 additions for the Home categories; his "Savor one" there is
// Savor, the card he names in every other row (SavorOne is a separate $39 card).
var categoryTable = []CategoryPick{
	{Category: "beginner", Label: "Beginner", Cards: []string{"Freedom Rise", "Discover it Cash Back"}},
	{Category: "dining", Label: "Dining", Cards: []string{"Amex Gold", "Freedom Flex", "Strata Premier", "Savor"}},
	{Category: "groceries", Label: "Groceries", Cards: []string{"Amex Gold", "Strata Premier", "Savor"}},
	{Category: "gas", Label: "Gas / EV", Cards: []string{"Sapphire Preferred", "Strata Premier"}},
	{Category: "streaming", Label: "Streaming", Cards: []string{"Sapphire Preferred", "Strata", "Savor"}},
	{Category: "other", Label: "Everything else", Cards: []string{"Double Cash", "Venture X", "Freedom Unlimited"}},
	{Category: "travel", Label: "Travel", Cards: []string{"Sapphire Reserve", "Platinum", "Venture X"}},
	{Category: "housing", Label: "Housing", Cards: []string{BiltBlue}},
	{Category: "online_shopping", Label: "Online shopping", Cards: []string{"Blue Cash Everyday"}},
	{Category: "entertainment", Label: "Entertainment", Cards: []string{"Savor", "Freedom Flex", "Double Cash"}},
	{Category: "drugstores", Label: "Drugstores", Cards: []string{"Freedom Flex", "Freedom Unlimited"}},
	{Category: "wholesale_clubs", Label: "Wholesale clubs", Cards: []string{"Venture X", "Freedom Unlimited"}},
	{Category: "utilities", Label: "Utilities", Cards: []string{"Double Cash", "Venture X", "Freedom Unlimited"}},
	{Category: "phone_internet", Label: "Phone & internet", Cards: []string{"Venture X", "Double Cash"}},
}

// CategoryTable returns a copy of the category guidance table.
func CategoryTable() []CategoryPick {
	out := make([]CategoryPick, len(categoryTable))
	for i, row := range categoryTable {
		out[i] = CategoryPick{Category: row.Category, Label: row.Label, Cards: append([]string{}, row.Cards...)}
	}
	return out
}
