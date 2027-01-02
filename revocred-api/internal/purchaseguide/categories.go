package purchaseguide

func regular(categories ...string) rule {
	return rule{Categories: categories, Note: "Some stores may not count. Check the issuer's terms."}
}
func conditional(note string, categories ...string) rule {
	return rule{Categories: categories, Conditional: true, Note: note}
}

// Capped keeps the record's own limit from being written a second time.
var quarterly = rule{Categories: []string{"groceries", "gas", "online-shopping", "wholesale-clubs", "general-purchases"}, Conditional: true, Capped: true, Note: "Only in the quarter's bonus categories, after you activate them. Up to $1,500 in purchases each quarter."}

var categoryReviewed = map[string]map[string]rule{
	"us-capital-one-quicksilver": {
		"Capital One Entertainment purchases":                                                    conditional("Only tickets bought through Capital One Entertainment.", "entertainment"),
		"Hotels, rental cars, vacation rentals and activities booked through Capital One Travel": {Categories: []string{"travel"}, Modes: []string{"capital-one-hotels-cars", "capital-one-flights-vacation"}, Note: "Only when you book through Capital One Travel. Flights do not count."},
	},
	"us-capital-one-savor-student-cash-rewards": {
		"Grocery stores (excludes superstores like Walmart & Target)":           regular("groceries"),
		"Dining (restaurants, cafes, bars, fast food, bakeries)":                regular("dining"),
		"Entertainment (movie theaters, live events, amusement parks and more)": regular("entertainment"),
		"Popular streaming services (e.g. Netflix, Hulu, Disney+)":              regular("streaming"),
	},
	"us-capital-one-savorone": {
		"Grocery stores, dining, entertainment and popular streaming services": regular("groceries", "dining", "entertainment", "streaming"),
	},
	"us-capital-one-venture-x": {
		"Capital One Entertainment purchases": conditional("Only tickets bought through Capital One Entertainment.", "entertainment"),
	},
	"us-chase-freedom-flex": {
		"Quarterly bonus categories after activation":                             quarterly,
		"Dining at restaurants, including takeout and eligible delivery services": regular("dining"),
		"Drugstore purchases":                       regular("drugstores"),
		"Lyft purchases through September 30, 2027": conditional("Only Lyft rides, through September 30, 2027.", "transit"),
	},
	"us-chase-freedom-rise": {
		"Dining at restaurants incl. takeout & eligible delivery (new cardmembers, first 6 months)":   {Note: "Ended in September 2026, so it is never shown."},
		"Lyft rideshare, bike/scooter, and membership purchased in the Lyft app (through 09/30/2027)": conditional("Only purchases in the Lyft app, through September 30, 2027.", "transit"),
	},
	"us-chase-freedom-unlimited": {
		"Dining at restaurants, including takeout and eligible delivery services": regular("dining"),
		"Drugstore purchases":                          regular("drugstores"),
		"Qualifying Lyft purchases through 09/30/2027": conditional("Only Lyft rides, through September 30, 2027.", "transit"),
	},
	"us-chase-sapphire-preferred": {
		"Dining including eligible delivery services":                           regular("dining"),
		"Select streaming services":                                             regular("streaming"),
		"Online grocery purchases (excluding Target, Walmart, wholesale clubs)": conditional("Only groceries you order online. Target, Walmart and wholesale clubs do not count.", "groceries"),
	},
	"us-chase-sapphire-reserve": {
		"Dining worldwide": regular("dining"),
	},
	"us-citi-strata": {
		"Supermarkets": regular("groceries"),
		"Gas and EV charging stations and select transit": regular("gas", "transit"),
		"One self-select category (fitness clubs, select streaming, live entertainment, cosmetic stores/barber shops/hair salons, or pet supply stores)": conditional("Only if you chose this as your bonus category.", "streaming", "entertainment"),
		"Restaurants": regular("dining"),
	},
	"us-citi-strata-elite": {
		"Restaurants on Citi Nights (Friday & Saturday 6 PM - 6 AM ET)": conditional("Only on Fridays and Saturdays, 6 PM to 6 AM Eastern.", "dining"),
		"Restaurants (any other time)":                                  regular("dining"),
	},
	"us-discover-it-cash-back": {
		"Rotating quarterly categories (activation required)": quarterly,
	},
}
