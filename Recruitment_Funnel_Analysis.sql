/* =====================================================================
   Milestone 6 : Recruitment Funnel and Hiring Efficiency Analysis
   Company     : Zentro Services
   Author      : Hriday Pratim Barman
   Programme   : NextLeap Business Analyst Fellowship
   Database    : SQLite (DBeaver)
   Tables      : Fact_Requisition (1 row = 1 job opening)
                 Fact_Interview   (1 row = 1 candidate application, full journey)
                 Dim_Calendar     (1 row = 1 date)
   Key         : Fact_Interview.Job_ID  ->  Fact_Requisition.Job_ID

   Funnel stages used in every query
     Application : every row in Fact_Interview
     Interview   : Interview_Status = 'Completed'
     Selection   : Final_Status     = 'Selected'
     Offer       : Offer_Date IS NOT NULL
     Joining     : Joining_Status   = 'Joined'
   ===================================================================== */


/* ---------------------------------------------------------------------
   SECTION A : DATA STRUCTURE AND BASELINE
   --------------------------------------------------------------------- */

-- Q1. How many rows does each table hold, and what date range does it cover?
SELECT 'Fact_Requisition'          AS table_name,
       COUNT(*)                    AS row_count,
       MIN(Recruitment_Start_Date) AS min_date,
       MAX(Recruitment_Start_Date) AS max_date
FROM   Fact_Requisition
UNION ALL
SELECT 'Fact_Interview',
       COUNT(*),
       MIN(Application_Date),
       MAX(Application_Date)
FROM   Fact_Interview;


-- Q2. Do the two tables connect cleanly on Job_ID, and is each candidate unique?
SELECT
    (SELECT COUNT(*) FROM Fact_Interview)                         AS applications,
    (SELECT COUNT(DISTINCT Candidate_ID) FROM Fact_Interview)     AS unique_candidates,
    (SELECT COUNT(*)
       FROM Fact_Interview i
       LEFT JOIN Fact_Requisition r ON r.Job_ID = i.Job_ID
      WHERE r.Job_ID IS NULL)                                     AS applications_without_requisition,
    (SELECT COUNT(*)
       FROM Fact_Requisition r
       LEFT JOIN Fact_Interview i ON i.Job_ID = r.Job_ID
      WHERE i.Job_ID IS NULL)                                     AS requisitions_without_applications,
    (SELECT COUNT(*) FROM Fact_Interview i
       JOIN Fact_Requisition r ON r.Job_ID = i.Job_ID
      WHERE i.Recruiter <> r.Recruiter)                           AS recruiter_mismatches;


-- Q3. Which values sit in the stage columns (used to define each funnel stage)?
SELECT 'Interview_Status' AS column_name, Interview_Status AS value, COUNT(*) AS candidates
FROM   Fact_Interview GROUP BY Interview_Status
UNION ALL
SELECT 'Final_Status', Final_Status, COUNT(*)
FROM   Fact_Interview GROUP BY Final_Status
UNION ALL
SELECT 'Offer_Date', CASE WHEN Offer_Date IS NULL THEN 'Blank' ELSE 'Has date' END, COUNT(*)
FROM   Fact_Interview GROUP BY CASE WHEN Offer_Date IS NULL THEN 'Blank' ELSE 'Has date' END
UNION ALL
SELECT 'Joining_Status', Joining_Status, COUNT(*)
FROM   Fact_Interview GROUP BY Joining_Status
ORDER BY column_name, candidates DESC;


-- Q4. How many applications reached each funnel stage?
SELECT
    COUNT(*)                                                          AS applications,
    SUM(CASE WHEN Interview_Status = 'Completed' THEN 1 ELSE 0 END)   AS interviews,
    SUM(CASE WHEN Final_Status     = 'Selected'  THEN 1 ELSE 0 END)   AS selected,
    SUM(CASE WHEN Offer_Date IS NOT NULL         THEN 1 ELSE 0 END)   AS offers,
    SUM(CASE WHEN Joining_Status   = 'Joined'    THEN 1 ELSE 0 END)   AS joined
FROM Fact_Interview;


-- Q5. Baseline: total requisitions, applications, joins and full-dataset conversion rate
SELECT
    (SELECT COUNT(*) FROM Fact_Requisition)                           AS total_requisitions,
    COUNT(*)                                                          AS total_applications,
    SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END)        AS total_joins,
    ROUND(100.0 * SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END)
          / COUNT(*), 2)                                              AS full_dataset_conversion_pct
FROM Fact_Interview;


-- Q6. Median days from requisition opening to each recorded join, and joins past 45 days
--     Median found with ROW_NUMBER (middle value of the sorted list)
WITH ttf AS (
    SELECT julianday(i.Joining_Date) - julianday(r.Recruitment_Start_Date) AS days_to_fill
    FROM   Fact_Interview i
    JOIN   Fact_Requisition r ON r.Job_ID = i.Job_ID
    WHERE  i.Joining_Status = 'Joined'
),
ranked AS (
    SELECT days_to_fill,
           ROW_NUMBER() OVER (ORDER BY days_to_fill) AS rn,
           COUNT(*)     OVER ()                      AS total
    FROM   ttf
)
SELECT
    (SELECT AVG(days_to_fill) FROM ranked
      WHERE rn IN ((total + 1) / 2, (total + 2) / 2))                 AS median_time_to_fill_days,
    (SELECT COUNT(*) FROM ttf WHERE days_to_fill > 45)                AS joins_over_45_days,
    (SELECT ROUND(100.0 * SUM(CASE WHEN days_to_fill > 45 THEN 1 ELSE 0 END)
                  / COUNT(*), 2) FROM ttf)                            AS pct_joins_over_45_days;


-- Q7. How many requisitions took more than 45 days from opening to closing?
WITH req_days AS (
    SELECT Job_ID,
           julianday(Closing_Date) - julianday(Recruitment_Start_Date) AS days_open
    FROM   Fact_Requisition
    WHERE  Closing_Date IS NOT NULL
),
ranked AS (
    SELECT days_open,
           ROW_NUMBER() OVER (ORDER BY days_open) AS rn,
           COUNT(*)     OVER ()                   AS total
    FROM   req_days
)
SELECT
    (SELECT COUNT(*) FROM req_days)                                   AS closed_requisitions,
    (SELECT AVG(days_open) FROM ranked
      WHERE rn IN ((total + 1) / 2, (total + 2) / 2))                 AS median_days_open,
    (SELECT COUNT(*) FROM req_days WHERE days_open > 45)              AS requisitions_over_45_days,
    (SELECT ROUND(100.0 * SUM(CASE WHEN days_open > 45 THEN 1 ELSE 0 END)
                  / COUNT(*), 2) FROM req_days)                       AS pct_over_45_days;


-- Q8. Data check: records after the analysis date (2 Dec 2026), conversion up to that date, longest offer-to-join gap
SELECT
    (SELECT COUNT(*) FROM Fact_Requisition WHERE Recruitment_Start_Date > '2026-12-02') AS requisitions_after_cutoff,
    (SELECT COUNT(*) FROM Fact_Interview   WHERE Application_Date       > '2026-12-02') AS applications_after_cutoff,
    (SELECT COUNT(*) FROM Fact_Interview   WHERE Joining_Date           > '2026-12-02') AS joins_after_cutoff,
    (SELECT COUNT(*) FROM Fact_Requisition WHERE Status = 'Open')                       AS open_requisitions,
    (SELECT ROUND(100.0 * SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END) / COUNT(*), 2)
       FROM Fact_Interview WHERE Application_Date <= '2026-12-02')                      AS conversion_up_to_cutoff,
    (SELECT MAX(julianday(Joining_Date) - julianday(Offer_Date))
       FROM Fact_Interview WHERE Joining_Status = 'Joined')                             AS max_days_offer_to_join;


/* ---------------------------------------------------------------------
   SECTION B : END-TO-END FUNNEL
   --------------------------------------------------------------------- */

-- Q9. End-to-end funnel: conversion rate, drop-off rate and drop-off volume per stage
WITH funnel AS (
    SELECT 1 AS stage_order, 'Application' AS stage, COUNT(*) AS reached
    FROM   Fact_Interview
    UNION ALL
    SELECT 2, 'Interview', SUM(CASE WHEN Interview_Status = 'Completed' THEN 1 ELSE 0 END)
    FROM   Fact_Interview
    UNION ALL
    SELECT 3, 'Selection', SUM(CASE WHEN Final_Status = 'Selected' THEN 1 ELSE 0 END)
    FROM   Fact_Interview
    UNION ALL
    SELECT 4, 'Offer',     SUM(CASE WHEN Offer_Date IS NOT NULL THEN 1 ELSE 0 END)
    FROM   Fact_Interview
    UNION ALL
    SELECT 5, 'Joining',   SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END)
    FROM   Fact_Interview
),
x AS (
    SELECT *,
           LEAD(stage)   OVER (ORDER BY stage_order) AS next_stage,
           LEAD(reached) OVER (ORDER BY stage_order) AS next_reached
    FROM   funnel
)
SELECT stage || ' -> ' || next_stage                         AS transition,
       reached,
       next_reached,
       ROUND(100.0 * next_reached / reached, 2)              AS conversion_rate,
       ROUND(100.0 * (reached - next_reached) / reached, 2)  AS dropoff_rate,
       reached - next_reached                                AS dropoff_volume
FROM   x
WHERE  next_reached IS NOT NULL
ORDER  BY stage_order;


-- Q10. Major drop-off test: share of all candidates lost, and drop-off rate vs 1.5x the average
WITH funnel AS (
    SELECT 1 AS stage_order, 'Application' AS stage, COUNT(*) AS reached FROM Fact_Interview
    UNION ALL
    SELECT 2, 'Interview', SUM(CASE WHEN Interview_Status = 'Completed' THEN 1 ELSE 0 END) FROM Fact_Interview
    UNION ALL
    SELECT 3, 'Selection', SUM(CASE WHEN Final_Status = 'Selected' THEN 1 ELSE 0 END) FROM Fact_Interview
    UNION ALL
    SELECT 4, 'Offer',     SUM(CASE WHEN Offer_Date IS NOT NULL THEN 1 ELSE 0 END) FROM Fact_Interview
    UNION ALL
    SELECT 5, 'Joining',   SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END) FROM Fact_Interview
),
x AS (
    SELECT stage_order,
           stage || ' -> ' || LEAD(stage) OVER (ORDER BY stage_order) AS transition,
           reached,
           LEAD(reached) OVER (ORDER BY stage_order)                  AS next_reached
    FROM   funnel
),
d AS (
    SELECT stage_order, transition,
           reached - next_reached                                AS dropoff_volume,
           100.0 * (reached - next_reached) / reached            AS dropoff_rate
    FROM   x
    WHERE  next_reached IS NOT NULL
)
SELECT transition,
       dropoff_volume,
       ROUND(dropoff_rate, 2)                                                   AS dropoff_rate,
       ROUND(100.0 * dropoff_volume / SUM(dropoff_volume) OVER (), 2)           AS share_of_all_lost,
       ROUND(1.5 * AVG(dropoff_rate) OVER (), 2)                                AS rate_threshold_1_5x_avg,
       CASE WHEN 100.0 * dropoff_volume / SUM(dropoff_volume) OVER () >= 20
              OR dropoff_rate >= 1.5 * AVG(dropoff_rate) OVER ()
            THEN 'Major drop-off' ELSE 'Not major' END                          AS verdict
FROM   d
ORDER  BY stage_order;


-- Q11. Monthly funnel: is conversion getting worse over time?
SELECT SUBSTR(Application_Date, 1, 7)                                   AS app_month,
       COUNT(*)                                                         AS applications,
       SUM(CASE WHEN Interview_Status = 'Completed' THEN 1 ELSE 0 END)  AS interviews,
       SUM(CASE WHEN Final_Status     = 'Selected'  THEN 1 ELSE 0 END)  AS selected,
       SUM(CASE WHEN Offer_Date IS NOT NULL         THEN 1 ELSE 0 END)  AS offers,
       SUM(CASE WHEN Joining_Status   = 'Joined'    THEN 1 ELSE 0 END)  AS joined,
       ROUND(100.0 * SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                             AS join_rate
FROM   Fact_Interview
GROUP  BY SUBSTR(Application_Date, 1, 7)
ORDER  BY app_month;


-- Q12. Quarterly stage conversion: which stage changed when the funnel worsened?
SELECT c.Year || '-Q' || c.Quarter                                                     AS app_quarter,
       COUNT(*)                                                                        AS applications,
       ROUND(100.0 * SUM(CASE WHEN i.Interview_Status = 'Completed' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                                            AS app_to_interview,
       ROUND(100.0 * SUM(CASE WHEN i.Final_Status = 'Selected' THEN 1 ELSE 0 END)
             / SUM(CASE WHEN i.Interview_Status = 'Completed' THEN 1 ELSE 0 END), 2)   AS interview_to_selection,
       ROUND(100.0 * SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / SUM(CASE WHEN i.Offer_Date IS NOT NULL THEN 1 ELSE 0 END), 2)           AS offer_to_join,
       ROUND(100.0 * SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                                            AS overall_join_rate
FROM   Fact_Interview i
JOIN   Dim_Calendar c ON c.Date = i.Application_Date
GROUP  BY c.Year, c.Quarter
ORDER  BY c.Year, c.Quarter;


/* ---------------------------------------------------------------------
   SECTION C : SEGMENTS
   Underperforming = join rate at least 20% below overall (32.43% x 0.8 = 25.94%)
   Minimum segment size = 30 candidates
   --------------------------------------------------------------------- */

-- Q13. Funnel by application source, sorted by join rate
SELECT Application_Source                                                AS segment,
       COUNT(*)                                                          AS applications,
       SUM(CASE WHEN Interview_Status = 'Completed' THEN 1 ELSE 0 END)   AS interviews,
       SUM(CASE WHEN Final_Status     = 'Selected'  THEN 1 ELSE 0 END)   AS selected,
       SUM(CASE WHEN Offer_Date IS NOT NULL         THEN 1 ELSE 0 END)   AS offers,
       SUM(CASE WHEN Joining_Status   = 'Joined'    THEN 1 ELSE 0 END)   AS joined,
       ROUND(100.0 * SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                              AS join_rate
FROM   Fact_Interview
GROUP  BY Application_Source
ORDER  BY join_rate;


-- Q14. Funnel by source with the minimum size rule and underperforming flag
SELECT Application_Source                                                AS source,
       COUNT(*)                                                          AS app,
       SUM(CASE WHEN Interview_Status = 'Completed' THEN 1 ELSE 0 END)   AS interview,
       SUM(CASE WHEN Final_Status     = 'Selected'  THEN 1 ELSE 0 END)   AS selected,
       SUM(CASE WHEN Joining_Status   = 'Joined'    THEN 1 ELSE 0 END)   AS joined,
       ROUND(100.0 * SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                              AS join_rate,
       CASE WHEN 100.0 * SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END)
                 / COUNT(*) < 32.43 * 0.8
            THEN 'Underperforming' ELSE 'OK' END                         AS flag
FROM   Fact_Interview
GROUP  BY Application_Source
HAVING COUNT(*) >= 30
ORDER  BY app DESC;


-- Q15. Funnel by department
SELECT r.Department                                                        AS department,
       COUNT(*)                                                            AS applications,
       SUM(CASE WHEN i.Interview_Status = 'Completed' THEN 1 ELSE 0 END)   AS interviews,
       SUM(CASE WHEN i.Offer_Date IS NOT NULL         THEN 1 ELSE 0 END)   AS offers,
       SUM(CASE WHEN i.Joining_Status   = 'Joined'    THEN 1 ELSE 0 END)   AS joined,
       ROUND(100.0 * SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                                AS join_rate,
       ROUND(100.0 * SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / SUM(CASE WHEN i.Offer_Date IS NOT NULL THEN 1 ELSE 0 END), 2) AS offer_to_join,
       CASE WHEN 100.0 * SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
                 / COUNT(*) < 32.43 * 0.8
            THEN 'Underperforming' ELSE 'OK' END                           AS flag
FROM   Fact_Interview i
LEFT   JOIN Fact_Requisition r ON r.Job_ID = i.Job_ID
GROUP  BY r.Department
HAVING COUNT(*) >= 30
ORDER  BY join_rate;


-- Q16. Funnel by role (position)
SELECT r.Position                                                          AS role,
       r.Department                                                        AS department,
       COUNT(*)                                                            AS applications,
       SUM(CASE WHEN i.Offer_Date IS NOT NULL         THEN 1 ELSE 0 END)   AS offers,
       SUM(CASE WHEN i.Joining_Status   = 'Joined'    THEN 1 ELSE 0 END)   AS joined,
       ROUND(100.0 * SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                                AS join_rate,
       CASE WHEN 100.0 * SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
                 / COUNT(*) < 32.43 * 0.8
            THEN 'Underperforming' ELSE 'OK' END                           AS flag
FROM   Fact_Interview i
LEFT   JOIN Fact_Requisition r ON r.Job_ID = i.Job_ID
GROUP  BY r.Position, r.Department
HAVING COUNT(*) >= 30
ORDER  BY join_rate;


-- Q17. Funnel by job location
SELECT r.Location                                                          AS location,
       r.Zone                                                              AS zone,
       COUNT(*)                                                            AS applications,
       SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)        AS joined,
       ROUND(100.0 * SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                                AS join_rate,
       CASE WHEN 100.0 * SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
                 / COUNT(*) < 32.43 * 0.8
            THEN 'Underperforming' ELSE 'OK' END                           AS flag
FROM   Fact_Interview i
LEFT   JOIN Fact_Requisition r ON r.Job_ID = i.Job_ID
GROUP  BY r.Location, r.Zone
HAVING COUNT(*) >= 30
ORDER  BY join_rate;


-- Q18. Funnel by recruiter and job location (minimum 30 candidates)
SELECT i.Recruiter,
       r.Location,
       COUNT(*)                                                            AS app,
       SUM(CASE WHEN i.Final_Status   = 'Selected' THEN 1 ELSE 0 END)      AS selected,
       SUM(CASE WHEN i.Joining_Status = 'Joined'   THEN 1 ELSE 0 END)      AS joined,
       ROUND(100.0 * SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                                AS join_rate
FROM   Fact_Interview i
LEFT   JOIN Fact_Requisition r ON r.Job_ID = i.Job_ID
GROUP  BY i.Recruiter, r.Location
HAVING COUNT(*) >= 30
ORDER  BY join_rate;


-- Q19. Join rate by requisition status (does the job's outcome drive the rate?)
SELECT r.Status                                                            AS requisition_status,
       COUNT(DISTINCT r.Job_ID)                                            AS requisitions,
       COUNT(*)                                                            AS applications,
       SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)        AS joined,
       ROUND(100.0 * SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                                AS join_rate
FROM   Fact_Interview i
LEFT   JOIN Fact_Requisition r ON r.Job_ID = i.Job_ID
GROUP  BY r.Status
ORDER  BY join_rate DESC;


-- Q20. Why were requisitions cancelled, and how many applicants did each reason waste?
SELECT COALESCE(r.Remarks, 'No reason recorded')                         AS cancellation_reason,
       COUNT(DISTINCT r.Job_ID)                                          AS requisitions,
       COUNT(i.Candidate_ID)                                             AS applicants_affected,
       SUM(CASE WHEN i.Interview_Status = 'Completed' THEN 1 ELSE 0 END) AS interviews_done,
       SUM(CASE WHEN i.Offer_Date IS NOT NULL THEN 1 ELSE 0 END)         AS offers_made
FROM   Fact_Requisition r
LEFT   JOIN Fact_Interview i ON i.Job_ID = r.Job_ID
WHERE  r.Status = 'Cancelled'
GROUP  BY COALESCE(r.Remarks, 'No reason recorded')
ORDER  BY applicants_affected DESC;


-- Q21. Recruiter join rate on all requisitions vs only completed (Filled or Closed) requisitions
SELECT i.Recruiter,
       COUNT(*)                                                            AS all_applications,
       ROUND(100.0 * SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                                AS join_rate_all,
       SUM(CASE WHEN r.Status = 'Cancelled' THEN 1 ELSE 0 END)             AS on_cancelled_jobs,
       SUM(CASE WHEN r.Status IN ('Filled', 'Closed') THEN 1 ELSE 0 END)   AS completed_job_applications,
       ROUND(100.0 * SUM(CASE WHEN r.Status IN ('Filled', 'Closed')
                               AND i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / SUM(CASE WHEN r.Status IN ('Filled', 'Closed') THEN 1 ELSE 0 END), 2)
                                                                           AS join_rate_completed_jobs
FROM   Fact_Interview i
LEFT   JOIN Fact_Requisition r ON r.Job_ID = i.Job_ID
GROUP  BY i.Recruiter
HAVING COUNT(*) >= 30
ORDER  BY join_rate_all;


-- Q22. Fair comparison: segment join rates after removing cancelled requisitions
WITH live AS (
    SELECT i.*, r.Department, r.Position, r.Location
    FROM   Fact_Interview i
    JOIN   Fact_Requisition r ON r.Job_ID = i.Job_ID
    WHERE  r.Status <> 'Cancelled'
),
base AS (
    SELECT 100.0 * SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END) / COUNT(*) AS base_rate
    FROM   live
),
seg AS (
    SELECT 'Location' AS segment_type, Location AS segment, Joining_Status FROM live
    UNION ALL SELECT 'Department', Department, Joining_Status FROM live
    UNION ALL SELECT 'Role',       Position,   Joining_Status FROM live
)
SELECT seg.segment_type,
       seg.segment,
       COUNT(*)                                                          AS applications,
       ROUND(100.0 * SUM(CASE WHEN seg.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                              AS join_rate,
       ROUND(MAX(base.base_rate), 2)                                     AS baseline_excl_cancelled,
       CASE WHEN 100.0 * SUM(CASE WHEN seg.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
                 / COUNT(*) < MAX(base.base_rate) * 0.8
            THEN 'Underperforming' ELSE 'OK' END                         AS flag
FROM   seg CROSS JOIN base
GROUP  BY seg.segment_type, seg.segment
HAVING COUNT(*) >= 30
ORDER  BY seg.segment_type, join_rate;


-- Q23. Segments excluded for size (fewer than 30 candidates)
SELECT 'Recruiter x Location' AS segment_type,
       i.Recruiter || ' / ' || r.Location AS segment,
       COUNT(*) AS applications,
       SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END) AS joined
FROM   Fact_Interview i
LEFT   JOIN Fact_Requisition r ON r.Job_ID = i.Job_ID
GROUP  BY i.Recruiter, r.Location
HAVING COUNT(*) < 30
ORDER  BY applications;


/* ---------------------------------------------------------------------
   SECTION D : SPEED
   Slow segment = median time to fill at least 25% above overall median (31 x 1.25 = 38.75 days)
   --------------------------------------------------------------------- */

-- Q24. Median stage cycle times between consecutive stages for the same candidate
WITH gaps AS (
    SELECT 1 AS step_order, 'Requisition open -> Application' AS step,
           julianday(i.Application_Date) - julianday(r.Recruitment_Start_Date) AS days
    FROM   Fact_Interview i JOIN Fact_Requisition r ON r.Job_ID = i.Job_ID
    WHERE  i.Joining_Status = 'Joined'
    UNION ALL
    SELECT 2, 'Application -> Interview',
           julianday(Interview_Date) - julianday(Application_Date)
    FROM   Fact_Interview WHERE Joining_Status = 'Joined'
    UNION ALL
    SELECT 3, 'Interview -> Offer',
           julianday(Offer_Date) - julianday(Interview_Date)
    FROM   Fact_Interview WHERE Joining_Status = 'Joined'
    UNION ALL
    SELECT 4, 'Offer -> Joining',
           julianday(Joining_Date) - julianday(Offer_Date)
    FROM   Fact_Interview WHERE Joining_Status = 'Joined'
),
ranked AS (
    SELECT step_order, step, days,
           ROW_NUMBER() OVER (PARTITION BY step_order ORDER BY days) AS rn,
           COUNT(*)     OVER (PARTITION BY step_order)               AS total
    FROM   gaps
)
SELECT step,
       MAX(total)                                                   AS joiners,
       AVG(CASE WHEN rn IN ((total + 1) / 2, (total + 2) / 2)
                THEN days END)                                      AS median_days
FROM   ranked
GROUP  BY step_order, step
ORDER  BY step_order;


-- Q25. Median time to fill by segment (department, role, location, source, recruiter) with slow flag
WITH ttf AS (
    SELECT r.Department, r.Position, r.Location, i.Application_Source, i.Recruiter,
           julianday(i.Joining_Date) - julianday(r.Recruitment_Start_Date) AS days_to_fill
    FROM   Fact_Interview i
    JOIN   Fact_Requisition r ON r.Job_ID = i.Job_ID
    WHERE  i.Joining_Status = 'Joined'
),
seg AS (
    SELECT 'Department' AS segment_type, Department         AS segment, days_to_fill FROM ttf
    UNION ALL SELECT 'Role',      Position,           days_to_fill FROM ttf
    UNION ALL SELECT 'Location',  Location,           days_to_fill FROM ttf
    UNION ALL SELECT 'Source',    Application_Source, days_to_fill FROM ttf
    UNION ALL SELECT 'Recruiter', Recruiter,          days_to_fill FROM ttf
),
ranked AS (
    SELECT segment_type, segment, days_to_fill,
           ROW_NUMBER() OVER (PARTITION BY segment_type, segment ORDER BY days_to_fill) AS rn,
           COUNT(*)     OVER (PARTITION BY segment_type, segment)                       AS total
    FROM   seg
)
SELECT segment_type,
       segment,
       MAX(total)                                                        AS joins,
       AVG(CASE WHEN rn IN ((total + 1) / 2, (total + 2) / 2)
                THEN days_to_fill END)                                   AS median_ttf,
       ROUND(100.0 * SUM(CASE WHEN days_to_fill > 45 THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                              AS pct_over_45,
       CASE WHEN AVG(CASE WHEN rn IN ((total + 1) / 2, (total + 2) / 2)
                          THEN days_to_fill END) >= 31 * 1.25
            THEN 'Slow' ELSE 'OK' END                                    AS speed_flag
FROM   ranked
GROUP  BY segment_type, segment
HAVING COUNT(*) >= 30
ORDER  BY segment_type, median_ttf DESC;


-- Q26. Median time to fill by job priority (does urgency change speed?)
WITH ttf AS (
    SELECT r.Priority,
           julianday(i.Joining_Date) - julianday(r.Recruitment_Start_Date) AS days_to_fill
    FROM   Fact_Interview i
    JOIN   Fact_Requisition r ON r.Job_ID = i.Job_ID
    WHERE  i.Joining_Status = 'Joined'
),
ranked AS (
    SELECT Priority, days_to_fill,
           ROW_NUMBER() OVER (PARTITION BY Priority ORDER BY days_to_fill) AS rn,
           COUNT(*)     OVER (PARTITION BY Priority)                       AS total
    FROM   ttf
)
SELECT Priority,
       MAX(total)                                                        AS joins,
       AVG(CASE WHEN rn IN ((total + 1) / 2, (total + 2) / 2)
                THEN days_to_fill END)                                   AS median_ttf,
       ROUND(100.0 * SUM(CASE WHEN days_to_fill > 45 THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                              AS pct_over_45
FROM   ranked
GROUP  BY Priority
ORDER  BY median_ttf;


-- Q27. Why are Critical and High priority jobs slower? (size of the job and wait for applicants)
WITH req AS (
    SELECT Priority,
           COUNT(*)                                                      AS requisitions,
           ROUND(AVG(Open_Positions), 1)                                 AS avg_open_positions,
           ROUND(AVG(julianday(Expected_Closing_Date)
                     - julianday(Recruitment_Start_Date)), 1)            AS avg_target_window_days
    FROM   Fact_Requisition
    GROUP  BY Priority
),
joins AS (
    SELECT r.Priority,
           ROUND(AVG(julianday(i.Application_Date)
                     - julianday(r.Recruitment_Start_Date)), 1)          AS avg_days_open_to_application,
           ROUND(AVG(julianday(i.Joining_Date)
                     - julianday(i.Offer_Date)), 1)                      AS avg_days_offer_to_join
    FROM   Fact_Interview i
    JOIN   Fact_Requisition r ON r.Job_ID = i.Job_ID
    WHERE  i.Joining_Status = 'Joined'
    GROUP  BY r.Priority
)
SELECT req.Priority,
       req.requisitions,
       req.avg_open_positions,
       req.avg_target_window_days,
       joins.avg_days_open_to_application,
       joins.avg_days_offer_to_join
FROM   req
JOIN   joins ON joins.Priority = req.Priority
ORDER  BY req.avg_open_positions DESC;


/* ---------------------------------------------------------------------
   SECTION E : DEEP DIVES
   --------------------------------------------------------------------- */

-- Q28. Does offered salary vs expected salary change joining?
SELECT CASE WHEN Offered_Salary >= Expected_Salary
            THEN 'Meets expectation' ELSE 'Below expectation' END        AS salary_fit,
       COUNT(*)                                                          AS offers,
       SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END)        AS joined,
       ROUND(100.0 * SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                              AS join_rate
FROM   Fact_Interview
WHERE  Offer_Date IS NOT NULL
GROUP  BY salary_fit;


-- Q29. Join rate by size of the salary gap (offered vs expected)
SELECT CASE
         WHEN Offered_Salary < Expected_Salary * 0.95 THEN '1. More than 5% below'
         WHEN Offered_Salary < Expected_Salary        THEN '2. 0-5% below'
         WHEN Offered_Salary <= Expected_Salary * 1.05 THEN '3. At or up to 5% above'
         ELSE                                              '4. More than 5% above'
       END                                                               AS salary_gap_band,
       COUNT(*)                                                          AS offers,
       SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END)        AS joined,
       ROUND(100.0 * SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                              AS join_rate,
       ROUND(100.0 * SUM(CASE WHEN Background_Verification = 'Pass' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                              AS verification_pass_rate
FROM   Fact_Interview
WHERE  Offer_Date IS NOT NULL
GROUP  BY salary_gap_band
ORDER  BY salary_gap_band;


-- Q30. Join rate by background verification result
SELECT Background_Verification                                           AS verification_status,
       COUNT(*)                                                          AS candidates,
       SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END)        AS joined,
       ROUND(100.0 * SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                              AS join_rate
FROM   Fact_Interview
WHERE  Offer_Date IS NOT NULL
GROUP  BY Background_Verification
ORDER  BY verification_status;


-- Q31. Where did the 45,083 offer-stage losses go? (verification result x joining status)
SELECT Background_Verification                                           AS verification_status,
       Joining_Status,
       COUNT(*)                                                          AS candidates,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)                AS share_of_offer_losses
FROM   Fact_Interview
WHERE  Offer_Date IS NOT NULL
  AND  Joining_Status <> 'Joined'
GROUP  BY Background_Verification, Joining_Status
ORDER  BY candidates DESC;


-- Q32. Pending verification and offer-to-join rate by offer quarter (did it worsen?)
SELECT c.Year || '-Q' || c.Quarter                                       AS offer_quarter,
       COUNT(*)                                                          AS offers,
       SUM(CASE WHEN i.Background_Verification = 'Pending' THEN 1 ELSE 0 END) AS pending,
       ROUND(100.0 * SUM(CASE WHEN i.Background_Verification = 'Pending' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                              AS pending_pct,
       ROUND(100.0 * SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                              AS offer_to_join
FROM   Fact_Interview i
JOIN   Dim_Calendar c ON c.Date = i.Offer_Date
WHERE  i.Offer_Date IS NOT NULL
GROUP  BY c.Year, c.Quarter
ORDER  BY c.Year, c.Quarter;


-- Q33. Pending verification by job priority on live and completed jobs (where is it stuck?)
SELECT r.Priority,
       COUNT(*)                                                          AS offers,
       SUM(CASE WHEN i.Background_Verification = 'Pending' THEN 1 ELSE 0 END) AS pending,
       ROUND(100.0 * SUM(CASE WHEN i.Background_Verification = 'Pending' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                              AS pending_pct,
       ROUND(100.0 * SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                              AS offer_to_join
FROM   Fact_Interview i
LEFT   JOIN Fact_Requisition r ON r.Job_ID = i.Job_ID
WHERE  i.Offer_Date IS NOT NULL
  AND  r.Status IN ('Filled', 'Closed', 'Open')
GROUP  BY r.Priority
ORDER  BY pending_pct DESC;


-- Q34. Pending verification by department on live and completed jobs
SELECT r.Department,
       COUNT(*)                                                          AS offers,
       SUM(CASE WHEN i.Background_Verification = 'Pending' THEN 1 ELSE 0 END) AS pending,
       ROUND(100.0 * SUM(CASE WHEN i.Background_Verification = 'Pending' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                              AS pending_pct,
       ROUND(100.0 * SUM(CASE WHEN i.Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                              AS offer_to_join
FROM   Fact_Interview i
LEFT   JOIN Fact_Requisition r ON r.Job_ID = i.Job_ID
WHERE  i.Offer_Date IS NOT NULL
  AND  r.Status IN ('Filled', 'Closed', 'Open')
GROUP  BY r.Department
HAVING COUNT(*) >= 30
ORDER  BY pending_pct DESC;


-- Q35. Why were candidates lost before the interview? (status x reason)
SELECT Interview_Status,
       Rejection_Reason,
       COUNT(*)                                                          AS candidates,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)                AS share_of_pre_interview_loss
FROM   Fact_Interview
WHERE  Interview_Status <> 'Completed'
GROUP  BY Interview_Status, Rejection_Reason
ORDER  BY candidates DESC;


-- Q36. Funnel by resume score band (is the pre-interview loss a screening filter?)
SELECT CASE WHEN Resume_Score < 60 THEN 'Below 60' ELSE '60 and above' END AS resume_band,
       COUNT(*)                                                          AS applications,
       SUM(CASE WHEN Interview_Status = 'Not Scheduled' THEN 1 ELSE 0 END) AS not_scheduled,
       SUM(CASE WHEN Interview_Status = 'No Show'       THEN 1 ELSE 0 END) AS interview_no_show,
       SUM(CASE WHEN Interview_Status = 'Completed'     THEN 1 ELSE 0 END) AS interviewed,
       SUM(CASE WHEN Joining_Status   = 'Joined'        THEN 1 ELSE 0 END) AS joined,
       ROUND(100.0 * SUM(CASE WHEN Joining_Status = 'Joined' THEN 1 ELSE 0 END)
             / COUNT(*), 2)                                              AS join_rate
FROM   Fact_Interview
GROUP  BY resume_band
ORDER  BY resume_band;


-- Q37. Share of low resume scores by source and by role (is one channel to blame?)
SELECT 'Source' AS segment_type, Application_Source AS segment, COUNT(*) AS applications,
       ROUND(100.0 * SUM(CASE WHEN Resume_Score < 60 THEN 1 ELSE 0 END) / COUNT(*), 2) AS low_score_pct
FROM   Fact_Interview
GROUP  BY Application_Source
UNION ALL
SELECT 'Role', r.Position, COUNT(*),
       ROUND(100.0 * SUM(CASE WHEN i.Resume_Score < 60 THEN 1 ELSE 0 END) / COUNT(*), 2)
FROM   Fact_Interview i
LEFT   JOIN Fact_Requisition r ON r.Job_ID = i.Job_ID
GROUP  BY r.Position
ORDER  BY segment_type, low_score_pct DESC;


-- Q38. Qualified candidates (score 60+) lost before interview, by reason
SELECT Interview_Status,
       Rejection_Reason,
       COUNT(*)                                                          AS candidates
FROM   Fact_Interview
WHERE  Resume_Score >= 60
  AND  Interview_Status <> 'Completed'
GROUP  BY Interview_Status, Rejection_Reason
ORDER  BY candidates DESC;


/* ---------------------------------------------------------------------
   SECTION F : PRIORITISATION
   --------------------------------------------------------------------- */

-- Q39. Loss buckets ranked by volume, with their rate and whether Zentro controls the cause
WITH buckets AS (
    SELECT 'Offer -> Join: verification pending' AS loss_bucket,
           SUM(CASE WHEN Offer_Date IS NOT NULL AND Joining_Status <> 'Joined'
                     AND Background_Verification = 'Pending' THEN 1 ELSE 0 END) AS lost,
           SUM(CASE WHEN Offer_Date IS NOT NULL THEN 1 ELSE 0 END)              AS base,
           'High - internal process' AS zentro_control
    FROM Fact_Interview
    UNION ALL
    SELECT 'Offer -> Join: passed verification, did not join',
           SUM(CASE WHEN Offer_Date IS NOT NULL AND Joining_Status <> 'Joined'
                     AND Background_Verification = 'Pass' THEN 1 ELSE 0 END),
           SUM(CASE WHEN Offer_Date IS NOT NULL THEN 1 ELSE 0 END),
           'Medium - offer terms and follow-up'
    FROM Fact_Interview
    UNION ALL
    SELECT 'Offer -> Join: verification failed',
           SUM(CASE WHEN Offer_Date IS NOT NULL AND Background_Verification = 'Fail' THEN 1 ELSE 0 END),
           SUM(CASE WHEN Offer_Date IS NOT NULL THEN 1 ELSE 0 END),
           'Low - candidate did not qualify'
    FROM Fact_Interview
    UNION ALL
    SELECT 'Application -> Interview: resume score below 60',
           SUM(CASE WHEN Interview_Status <> 'Completed' AND Resume_Score < 60 THEN 1 ELSE 0 END),
           COUNT(*),
           'Low - screening working as intended'
    FROM Fact_Interview
    UNION ALL
    SELECT 'Application -> Interview: qualified (60+) not scheduled or no-show',
           SUM(CASE WHEN Interview_Status <> 'Completed' AND Resume_Score >= 60 THEN 1 ELSE 0 END),
           COUNT(*),
           'High - scheduling and reminders'
    FROM Fact_Interview
    UNION ALL
    SELECT 'Interview -> Selection: not selected',
           SUM(CASE WHEN Interview_Status = 'Completed' AND Final_Status <> 'Selected' THEN 1 ELSE 0 END),
           SUM(CASE WHEN Interview_Status = 'Completed' THEN 1 ELSE 0 END),
           'Low - panel decision'
    FROM Fact_Interview
)
SELECT loss_bucket,
       lost,
       ROUND(100.0 * lost / base, 2)                          AS loss_rate_of_stage,
       ROUND(100.0 * lost / SUM(lost) OVER (), 2)             AS share_of_all_lost,
       zentro_control
FROM   buckets
ORDER  BY lost DESC;
