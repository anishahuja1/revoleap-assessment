-- PostgreSQL
CREATE TABLE applications (
  id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  student_id   bigint      NOT NULL,
  job_id       bigint      NOT NULL,
  status       text        NOT NULL DEFAULT 'submitted'
               CHECK (status IN ('submitted','shortlisted','rejected','withdrawn')),
  submitted_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT one_application_per_job UNIQUE (student_id, job_id)
);

-- Serves "latest 20 for one job": equality on job_id, then already in sort order,
-- so PostgreSQL can stop after 20 rows without sorting. Cost: one more write per insert.
CREATE INDEX applications_job_latest ON applications (job_id, submitted_at DESC, id DESC);

-- Safe under concurrent retries: the unique constraint decides the winner.
-- $1 = student_id (from the login session, not the request body), $2 = job_id
INSERT INTO applications (student_id, job_id)
VALUES ($1, $2)
ON CONFLICT (student_id, job_id) DO NOTHING
RETURNING id, status, submitted_at;

-- No row returned means it already exists. Run this as a SEPARATE statement
-- (READ COMMITTED) and return the original result with HTTP 200 (201 if new).
SELECT id, status, submitted_at FROM applications
WHERE student_id = $1 AND job_id = $2;

-- Latest 20 applications for one job
SELECT id, student_id, status, submitted_at
FROM applications
WHERE job_id = $1
ORDER BY submitted_at DESC, id DESC
LIMIT 20;

/* Restore test (before application day, then monthly)
   1. Note a UTC time T; record row count and max(id) for rows up to T.
   2. Point-in-time restore to a NEW private RDS instance at T (never over production).
   3. Compare counts and max(id); confirm the constraint and index exist (\d applications).
   4. Confirm no duplicate (student_id, job_id); run both queries from an isolated app task.
   5. Record time taken (recovery time) and newest row recovered (data loss), then delete the copy.
*/
