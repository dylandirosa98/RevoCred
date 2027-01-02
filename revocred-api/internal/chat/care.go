package chat

import (
	"regexp"
	"strings"
)

// Members sometimes type things a card assistant should not keep or answer as
// a card question: their full card number, or that they are in danger.

// numberGap is what people and copied text put between the groups of a number:
// up to three spaces (also unbreakable ones), dots or dashes of any kind.
const numberGap = `[ \x{00a0}\x{2007}\x{2009}\x{202f}.\x{2010}-\x{2015}\x{2212}-]{0,3}`

var (
	cardNumberPattern = regexp.MustCompile(`\b(?:` +
		`(?:\d{4}` + numberGap + `){3}\d{3,4}` + // fours, and Amex typed in fours
		`|3\d{3}` + numberGap + `\d{6}` + numberGap + `\d{4,5}` + // Amex and Diners
		`|\d{13,19})\b`)
	// What often follows a card number: its expiry date and security code.
	cardExtrasPattern = regexp.MustCompile(`(\[number removed\])(?:\s+(?i:exp(?:iry|ires|iration)?\.?:?\s*)?\d{1,2}/\d{2,4})?(?:\s+\d{3,4}\b)?`)
	amountPattern     = regexp.MustCompile(`\d+`)

	idNumberPattern      = regexp.MustCompile(`\b\d{3}[\x{2010}-\x{2015}\x{2212}-]\d{2}[\x{2010}-\x{2015}\x{2212}-]\d{4}\b`)
	namedIDNumberPattern = regexp.MustCompile(`(?i)\b(ssn|social(?:\s+security)?)((?:\s+(?:number|no|num|is|was))*[^0-9a-z]{0,4})\d{3}` + numberGap + `\d{2}` + numberGap + `\d{4}\b`)
	securityCodePattern  = regexp.MustCompile(`(?i)\b(cvv2?|cvc2?|cvn|cid|security code)((?:\s+(?:code|number|no|is|was|on it|it's))*[^0-9a-z]{0,4})\d{3,4}\b`)
)

// WithoutCardNumbers takes payment card numbers, security codes and Social
// Security numbers out of a message, so they are neither saved nor sent to AI.
func WithoutCardNumbers(text string) (string, bool) {
	out := cardNumberPattern.ReplaceAllStringFunc(text, func(match string) string {
		if !isCardNumber(match) {
			return match
		}
		return "[number removed]"
	})
	if out != text {
		out = cardExtrasPattern.ReplaceAllString(out, "$1")
	}
	out = idNumberPattern.ReplaceAllString(out, "[number removed]")
	out = namedIDNumberPattern.ReplaceAllString(out, "$1$2[number removed]")
	out = securityCodePattern.ReplaceAllString(out, "$1$2[removed]")
	return out, out != text
}

// isCardNumber tells a card number from four amounts in a row, which pass the
// check digit by chance one time in ten.
func isCardNumber(match string) bool {
	groups := amountPattern.FindAllString(match, -1)
	digits := strings.Join(groups, "")
	if digits[0] < '2' || digits[0] > '6' || !luhnValid(digits) {
		return false
	}
	round := 0
	for _, group := range groups {
		if len(group) == 4 && group[0] != '0' && group[3] == '0' {
			round++
		}
	}
	return len(groups) < 4 || round < 3
}

// luhnValid is the check digit test every payment card number passes.
func luhnValid(digits string) bool {
	sum, double := 0, false
	for index := len(digits) - 1; index >= 0; index-- {
		digit := int(digits[index] - '0')
		if double {
			if digit *= 2; digit > 9 {
				digit -= 9
			}
		}
		sum += digit
		double = !double
	}
	return sum%10 == 0
}

var (
	// Money talk that only looks like a call for help.
	moneyTalkPattern = regexp.MustCompile(`\blife (?:savings?|insurance|insured|assurance|polic(?:y|ies)|annuit(?:y|ies))\b` +
		`|\b(?:hurt|harm)(?:ing)? myself (?:with|by) (?:\w+ ){0,3}(?:applications?|applying|fees?|inquir(?:y|ies)|debt|interest|aprs?|spending|payments?|too many cards|closing|opening|cancell?ing)\b` +
		`|\bcut(?:ting)? myself (?:off|out|some|a break|a deal)\b`)
	supportPattern = regexp.MustCompile(`\bsuicid(?:e|al)\b|\bself[- ]harm` +
		`|\b(?:kill|hurt|harm|cut|hang|unalive)(?:t?ing)? myself\b` +
		`|\b(?:end|ending|take|taking) my (?:own )?life\b|\bend(?:ing)? it all\b` +
		`|\bi (?:(?:just|really|only|honestly|kinda|still|sometimes) )*(?:want to|wanna) (?:die|be dead)\b|(?:^|[.!?,;] ?)(?:just )?(?:want to|wanna) die\b` +
		`|\b(?:i'?m|i am) (?:\w+ )?(?:going to|gonna) die\b` +
		`|\bwish i (?:was|were) (?:dead|never born)\b|\bbetter off dead\b|\bbetter off without me\b` +
		`|\bno (?:reason|point) (?:to live|in living|to (?:go|keep) on living)\b|\bnothing (?:left )?to live for\b` +
		`|\b(?:don'?t|do not) (?:want to|wanna) (?:live|be alive|exist)(?: any ?more| any longer| like this| this life| my life)*(?: ?[.!?,;]| ?$| (?:and|but|because|cause|since)\b)` +
		`|\b(?:don'?t|do not) (?:want to|wanna) (?:live|be alive|exist|be here) any ?(?:more|longer)\b` +
		`|\b(?:can'?t|cannot) go on (?:any ?more|any longer|like this|living)\b`)
)

// NeedsSupport reports that someone writes about hurting themselves.
func NeedsSupport(text string) bool {
	text = strings.Join(strings.Fields(strings.ToLower(strings.ReplaceAll(text, "’", "'"))), " ")
	text = strings.ReplaceAll(text, "my self", "myself")
	return supportPattern.MatchString(moneyTalkPattern.ReplaceAllString(text, "money"))
}

func supportReply() Reply {
	blocks := []Block{
		{Type: "paragraph", Text: "I am sorry you are going through this. I can only help with cards, but someone can talk with you right now: call or text 988, the Suicide & Crisis Lifeline. It is free, private and open day and night in the US."},
		{Type: "paragraph", Text: "If you are in danger, call 911."},
	}
	return Reply{Blocks: blocks, Text: RenderText(blocks), Basic: true}
}
