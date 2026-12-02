# Recruitment Funnel and Hiring Efficiency Analysis

**NextLeap Business Analyst Fellowship · Milestone 6 · December 2026**  
**Author:** Hriday Pratim Barman

An end-to-end analysis of Zentro Services’ hiring journey, from requisition and application through interview, selection, offer, and joining. The case asks where candidates drop out, how long each step takes, and which problems are most actionable for Talent Acquisition.

## Deliverables

- [Read the 40-page analysis report](Recruitment_Funnel_Report.pdf) — stage definitions, baseline, funnel over time, segments, median cycle times, two deep dives, and prioritized recommendations.
- [Review the numbered SQL queries](Recruitment_Funnel_Analysis.sql) — 39 SQLite queries in run order, with comments describing each question.
- [View the animated hiring funnel](Recruitment_Funnel.gif).

![Animated recruitment funnel](Recruitment_Funnel.gif)

## Headline findings

- The supplied full dataset contains **200,355 applications** and **64,966 recorded joins**, an overall application-to-join conversion rate of **32.43%**.
- **72,065** applications did not reach interview, while **45,083** offers did not turn into recorded joins. Together these stages account for **86.5%** of recorded funnel losses.
- The median time from requisition opening to a recorded join is **31 days**. This is a joiner-only measure and does not describe positions that were never filled.
- Salary gaps and pending background verification are associated with offer-stage losses; the available data cannot establish causation or measure verification/training duration because those dates are absent.

## Method and scope

The analysis uses SQLite in DBeaver. Requisitions and application journeys connect on Job_ID; LEFT JOINs retain candidates who never reached later stages. Medians use ROW_NUMBER. The source data includes applications dated after the **2 December 2026** analysis date, so the report distinguishes the full-dataset rate from the rate for applications dated on or before that day (**32.78%**) and treats recent trends as provisional.

The underlying recruitment dataset is not included in this repository. The SQL expects the case’s Fact_Requisition, Fact_Interview, and Dim_Calendar tables.
