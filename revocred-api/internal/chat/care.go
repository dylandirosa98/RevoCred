package chat

import "regexp"

// Members sometimes type things a card assistant should not keep or answer as
// a card question: their full card number, or that they are in danger.

var (
	cardNumberPattern   = regexp.MustCompile(`\b(?:(?:\d{4}[ -]?){3}\d{4}|3[47]\d{2}[ -]?\d{6}[ -]?\d{5})\b`)
	idNumberPattern     = regexp.MustCompile(`\b\d{3}-\d{2}-\d{4}\b`)
	securityCodePattern = regexp.MustCompile(`(?i)\b(cvv2?|cvc2?|cid|security code)(\D{0,4})\d{3,4}\b`)
	supportPattern      = regexp.MustCompile(`(?i)\b(?:suicid(?:e|al)|self[- ]harm|(?:kill|hurt|harm|cut)(?:ing)? my ?self|(?:end|ending|take|taking) my (?:own )?life|(?:want|wanna|going) to die|(?:don['’]?t|do not) want to (?:live|be alive)|better off dead)\b`)
)

// WithoutCardNumbers takes payment card numbers, security codes and Social
// Security numbers out of a message, so they are neither saved nor sent to AI.
func WithoutCardNumbers(text string) (string, bool) {
	out := cardNumberPattern.ReplaceAllStringFunc(text, func(match string) string {
		if !luhnValid(match) {
			return match
		}
		return "[number removed]"
	})
	out = idNumberPattern.ReplaceAllString(out, "[number removed]")
	out = securityCodePattern.ReplaceAllString(out, "$1$2[removed]")
	return out, out != text
}

// luhnValid is the check digit test every payment card number passes.
func luhnValid(number string) bool {
	sum, double := 0, false
	for index := len(number) - 1; index >= 0; index-- {
		if number[index] < '0' || number[index] > '9' {
			continue
		}
		digit := int(number[index] - '0')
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

// NeedsSupport reports that someone writes about hurting themselves.
func NeedsSupport(text string) bool { return supportPattern.MatchString(text) }

func supportReply() Reply {
	blocks := []Block{
		{Type: "paragraph", Text: "I am sorry you are going through this. I can only help with cards, but someone can talk with you right now: call or text 988, the Suicide & Crisis Lifeline. It is free, private and open day and night in the US."},
		{Type: "paragraph", Text: "If you are in danger, call 911."},
	}
	return Reply{Blocks: blocks, Text: RenderText(blocks), Basic: true}
}
