---
name: metabase-scenarios
description: The phrases of the step pack for Metabase (@webship-js/metabase-steps) for webship-js scenarios of a Metabase project built in the container-based Webship Workspace (DDEV by default) with cmd-metabase-project.sh — signing in as the admin or a user the scenario made, a wrong password refused, the session cookies safe for the scheme, people made by the admin, SQL questions typed and run, a table's rows counted, results read, questions saved and opened, dashboards and their cards, collections, no outside requests. Use when writing or fixing a feature for such a project, or when a step about the BI app does not match.
---

# Scenarios for a Metabase project

A person signs in, asks the database a question (in SQL, or by picking a table and counting its rows), keeps the
answer, and puts it on a dashboard for others. The pack's phrases say "the BI app", never the platform's name. The
workspace is container-based (DDEV by default). The examples are whole features: `examples/session.feature` (the
admin's session and its cookies, a wrong password, a member's account), `examples/questions.feature` (a SQL question
saved and opened, rows counted) and `examples/dashboards.feature` (a collection, a dashboard with a card).

## The book

For any automated functional testing in this work (a Gherkin feature, a step definition, choosing a
step, a test run and its failures), read the book *Automated Functional Testing Recipes* first.

- **Where.** Use the first that exists: `.claude/automated-functional-testing-recipes/` in the project,
  `~/.claude/automated-functional-testing-recipes/` (installed by webship/webship-js-ai-agent,
  webship/webship-js-skills or webship/ai-agents), or
  https://github.com/webship/webship-js-ai-agent/tree/2.0.x/automated-functional-testing-recipes
- **How.** Its `README.md` first, then the chapter that matches the task (one file per chapter,
  named by its subject), not the single complete file.
- **Which wins.** The installed webship-js package and the step pack are the source of truth for
  step phrasing. When they differ from the book, follow them and say so.
- **For Metabase.** Start with `ch10-authentication-authorization.md` (signing in, a user who is not an admin),
  `ch06-form-testing-recipes.md` (the save and create dialogs), `ch08-modal-dialog-testing.md` (the pickers) and
  `ch07-waiting-dynamic-content.md` (a query's results, which come after it runs).

## Keeping a suite green

- The admin is admin@example.com; its password is read from `.webship-metabase/admin-password` (the testing setup names
  the file). Never write a password into a feature. The builder makes the admin through the setup API, so the setup is
  never left open.
- A project has the made-up sample database "Allotment Society": members (name, joined, role), plots (number, size_m2,
  rent, holder_id) and harvests (plot_id, crop, kg, harvested_on). Ask it questions; name a table and a column as the app
  shows them (Harvests, Crop).
- Every question, dashboard, collection and user a scenario makes is removed at its end, by its exact name; a name two
  items share is refused, never guessed. Give what a scenario makes a name of its own.
- The session is in cookies (`metabase.SESSION`, `metabase.DEVICE`): the pack keeps their values secret, and "safe for its
  scheme" checks them HttpOnly, SameSite, and Secure on https.

## The phrases

20 step definitions; each has five examples in its JSDoc block.

### `metabase-session.steps.js` (9)

- `Given I am signed in to the BI app as its admin`
- `Given I am signed in to the BI app as "<e-mail>"` (a user the scenario made)
- `When I sign out of the BI app`
- `Then I should be signed out of the BI app`
- `Then the BI app should refuse "<e-mail>" with a wrong password`
- `Then the BI app's cookies should be safe for its scheme`
- `Given the BI app has a user "<first> <last>" with the e-mail "<e-mail>"`
- `Then the BI app should list the user "<full name>"`
- `Then the BI app should make no outside requests`

### `metabase-questions.steps.js` (11)

- `When I ask the SQL question "<sql>" of the database "<database>"`
- `When I count the rows of the table "<table>" of the database "<database>"` (optionally `by "<column>"`)
- `Then the result should show <n> rows`
- `Then the result should include "<text>"`
- `When I save the question as "<name>"` (optionally `in the collection "<collection>"`)
- `When I open the question "<name>"`
- `When I create the dashboard "<name>"`
- `When I add the question "<question>" to the dashboard "<dashboard>"`
- `Then the dashboard "<dashboard>" should show the card "<question>"` (optionally `with "<text>"`)
- `When I create the collection "<name>"`
- `Then the collection "<collection>" should hold "<item>"`
