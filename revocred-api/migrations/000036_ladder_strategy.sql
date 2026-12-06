-- +goose Up
-- Client ladder strategy (2026-12-05). The questionnaire now asks the travel
-- follow-up "flights, hotels or both"; it is stored with the other factoring
-- answers. Empty means the answer predates the question (or the goal is cash
-- back); the engine then uses the combined flights-and-hotels ladder.
ALTER TABLE revocred.questionnaire_responses
    ADD COLUMN travel_focus TEXT NOT NULL DEFAULT ''
    CHECK (travel_focus IN ('', 'flights', 'hotels', 'both'));

-- Ladder strategies use new codes (S10-S17). Retired matrix codes S01-S09 stay
-- valid so existing provenance rows keep their meaning; they are never reused.
ALTER TABLE revocred.issued_recommendations
    DROP CONSTRAINT issued_recommendations_strategy_code_check;
ALTER TABLE revocred.issued_recommendations
    ADD CONSTRAINT issued_recommendations_strategy_code_check
    CHECK (strategy_code ~ '^S(0[1-9]|1[0-7])$');

-- A saved plan now issues the ladder's next card, not the modeled rank-1 card.
ALTER TABLE revocred.issued_recommendations
    DROP CONSTRAINT issued_recommendations_source_check;
ALTER TABLE revocred.issued_recommendations
    ADD CONSTRAINT issued_recommendations_source_check
    CHECK (source IN ('bootstrap_next', 'saved_rank1', 'legacy_questionnaire_rank1', 'saved_next'));

-- +goose Down
DELETE FROM revocred.issued_recommendations
WHERE strategy_code !~ '^S0[1-9]$' OR source = 'saved_next';
ALTER TABLE revocred.issued_recommendations
    DROP CONSTRAINT issued_recommendations_source_check;
ALTER TABLE revocred.issued_recommendations
    ADD CONSTRAINT issued_recommendations_source_check
    CHECK (source IN ('bootstrap_next', 'saved_rank1', 'legacy_questionnaire_rank1'));
ALTER TABLE revocred.issued_recommendations
    DROP CONSTRAINT issued_recommendations_strategy_code_check;
ALTER TABLE revocred.issued_recommendations
    ADD CONSTRAINT issued_recommendations_strategy_code_check
    CHECK (strategy_code ~ '^S0[1-9]$');
ALTER TABLE revocred.questionnaire_responses DROP COLUMN travel_focus;
