-- preload: pg_wait_sampling
-- https://github.com/postgrespro/pg_wait_sampling
CREATE EXTENSION pg_wait_sampling;

SELECT pg_sleep(1);

SELECT plan(2);
SELECT ok(
    (
        SELECT count(*) > 0 FROM pg_wait_sampling_profile
        WHERE pid = pg_backend_pid() AND event = 'PgSleep'
    ),
    'waits are sampled into the profile'
);
-- The history is a ring of the last history_size samples, of every process: with many of them (on
-- the all server), it soon forgets. Read it right after a sleep.
CREATE FUNCTION sleep_is_in_history() RETURNS boolean LANGUAGE sql AS $$
    SELECT pg_sleep(1);
    SELECT EXISTS (
        SELECT FROM pg_wait_sampling_history
        WHERE pid = pg_backend_pid() AND event = 'PgSleep'
    );
$$;
SELECT ok(sleep_is_in_history(), 'waits are kept in the history');
SELECT * FROM finish(TRUE);
