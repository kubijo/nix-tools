*** Settings ***
Documentation    Check the greeting.

Resource         words.resource


*** Test Cases ***
Greets The Reader
    [Documentation]  Check the returned greeting.
    ${message}=    Greeting
    Should Be Equal    ${message}    Hello
