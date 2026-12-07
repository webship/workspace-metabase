Feature: The project's Metabase
  As the treasurer of the society the project serves
  I want to sign in, ask the sample database a question and keep it on a dashboard
  So that I know the app works for its people

  Scenario: The admin signs in, its cookies are safe, and it signs out
    Given I am signed in to the BI app as its admin
    Then the BI app's cookies should be safe for its scheme
    When I sign out of the BI app
    Then I should be signed out of the BI app
    And the BI app should make no outside requests

  Scenario: A question of the sample database on a dashboard
    Given I am signed in to the BI app as its admin
    When I ask the SQL question "select crop, sum(kg) as total from harvests group by crop order by total desc" of the database "Allotment Society"
    Then the result should show 5 rows
    When I save the question as "First harvest"
    And I create the dashboard "First board"
    And I add the question "First harvest" to the dashboard "First board"
    Then the dashboard "First board" should show the card "First harvest" with "Potatoes"
