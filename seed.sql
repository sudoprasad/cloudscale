CREATE TABLE IF NOT EXISTS marks (student INT PRIMARY KEY, score INT NOT NULL);
INSERT INTO marks (student, score)
SELECT n, 40 + MOD(n,61) FROM generate_series(1,1000) AS g(n)
ON CONFLICT (student) DO NOTHING;
