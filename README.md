# Salesforce DX Project

Salesforce DX is a development approach that brings source-driven development, team collaboration, and continuous integration to the Salesforce Platform. Instead of working directly in an org through a web browser, you work with metadata as source files in a local DX project, track changes in version control, and deploy through automated processes.

This project template gets you started with the tools and structure you need to build Salesforce applications using source control, scratch orgs, and the Salesforce CLI.

## Prerequisites

Before you start, make sure you have:

- **Salesforce CLI** - Download from [developer.salesforce.com/tools/salesforcecli](https://developer.salesforce.com/tools/salesforcecli). See [Install Salesforce CLI](https://developer.salesforce.com/docs/atlas.en-us.sfdx_setup.meta/sfdx_setup/sfdx_setup_install_cli.htm) for details.
- **VS Code with Salesforce Extension Pack** - See [Installation Instructions](https://developer.salesforce.com/docs/platform/sfvscode-extensions/guide/install.html) for details. Includes the Agentforce Vibes extension.
- **A development org** - Sign up for a free Developer Edition org [here](https://developer.salesforce.com/signup).
- **Dev Hub enabled** (optional, required to create scratch orgs) - You can enable Dev Hub in your development org under Setup > Dev Hub.  See [Provide Developers Access to Salesforce DX Tools](https://developer.salesforce.com/docs/atlas.en-us.sfdx_dev.meta/sfdx_dev/sfdx_setup_dx_tools.htm).

## Project Structure

Your DX project follows this structure:

- **`force-app/main/default/`** - Your metadata source files live in this default package directory. You can configure additional package directories in the `sfdx-project.json` file.
- **`config/`** - Scratch org definitions and project settings
- **`scripts/`** - Automation scripts for common tasks
- **`sfdx-project.json`** - Project manifest that defines package directories, namespace, API version, and other project-level settings

See [Salesforce DX Project Configuration](https://developer.salesforce.com/docs/atlas.en-us.sfdx_dev.meta/sfdx_dev/sfdx_dev_ws_config.htm).

## Get Started

Ready to start developing? The [Get Started with Salesforce DX](https://developer.salesforce.com/docs/atlas.en-us.sfdx_dev.meta/sfdx_dev/sfdx_dev_get_started_dx.htm) guide walks you through your first project, from creating a scratch org to creating a simple Apex class or LWC to deploying your code to a sandbox.

## Common Salesforce CLI Commands

Here are common CLI commands that you'll use the most:

- `sf org login web`: Authorize an org
- `sf org open`: Open your org in a browser
- `sf org create scratch`: Create a scratch org
- `sf project deploy start`: Deploy metadata to your org
- `sf project retrieve start`: Retrieve metadata from your org
- `sf template generate <artifact>`: Scaffold new components, such as Apex classes and triggers, LWC components, Lightning apps, and more
- `sf apex <command>`: Run Apex tests, run anonymous Apex blocks, and view logs
- `sf data <command>`: Work with test data
- `sf alias <command>`: Manage org aliases
- `sf config <command>`: Configure CLI settings

## Use Agentforce Vibes to Build Lightning Apps

Transform your ideas into custom Lightning apps that extend CRM workflows directly in Lightning Experience. Through natural conversations with Agentforce Vibes, implement custom objects and fields, complex business logic, and dynamic UI components. See [Build a Lightning App Using Agentforce Vibes](https://developer.salesforce.com/docs/platform/einstein-for-devs/guide/lexapp-overview.html).

## Additional Resources

- [Agentforce Vibes Developer Guide](https://developer.salesforce.com/docs/platform/einstein-for-devs/guide/einstein-overview.html)
- [Salesforce CLI Installation Guide](https://developer.salesforce.com/docs/atlas.en-us.sfdx_setup.meta/sfdx_setup/sfdx_setup_intro.htm)
- [Salesforce DX Developer Guide](https://developer.salesforce.com/docs/atlas.en-us.sfdx_dev.meta/sfdx_dev/)
- [Salesforce CLI Command Reference](https://developer.salesforce.com/docs/atlas.en-us.sfdx_cli_reference.meta/sfdx_cli_reference/)
- [Salesforce CLI Plugin Development Guide](https://developer.salesforce.com/docs/platform/salesforce-cli-plugin/guide/conceptual-overview.html)
- [Salesforce VS Code Extensions Documentation](https://developer.salesforce.com/tools/vscode/)

## Pattern-Based Trigger Cards (Stage 1 Explaianation)

Code ratne se yaad nahi rehta; **Problem-to-Pattern Mapping** yaad rehti hai. Har concept ke liye apni notebook, Notion, ya README mein ek 4-line Trigger Card banayein:

1. **Triggering Signal (Kab use karna hai?):** Requirement mein kaunsa keyword dekhte hi yeh pattern yaad aana chahiye.
2. **Core Pattern (3-Step Skeleton):** Code ka exact flow.
3. **Trap / Governor Limit (Kya galat ho sakta hai?):** Production bug jo is pattern mein aa sakta hai.
4. **One-Liner Interview Pitch:** 15 seconds mein pattern kaise explain karein.

### Card 1: Bulkified Parent Lookup & Validation

- **Signal:** "Child record save hone se pehle Parent ki field check karni hai" (for example, Warranty Active hai ya nahi).
- **3-Step Skeleton:** `Collect Parent IDs in Set<Id>` -> `Query Parent into Map<Id, Parent__c>` -> `Loop Child, get Parent from Map, call addError()`.
- **Trap:** Loop ke andar SOQL likhne se `101 SOQL Error` aa sakta hai. `parentMap.get(id)` par null check na lagane se `NullPointerException` aa sakta hai.
- **Pitch:** "Main hamesha `Before` context mein `Set<Id>` aur `Map` pattern use karta hoon, taaki 200+ records ke bulk upload mein sirf 1 SOQL query lage aur invalid records database commit se pehle block ho jayein."

### Card 2: Zero-SOQL Configuration & Bypass

- **Signal:** "Limits, mappings, ya trigger on/off switch chahiye bina deployment ke."
- **3-Step Skeleton:** `Create Custom Metadata (__mdt)` -> `Load via Metadata__mdt.getAll().values()` -> `Map by Key / Check Bypass in Base TriggerHandler`.
- **Trap:** `getAll()` Long Text Area ke sirf 255 characters lata hai; us field ke liye SOQL zaroori hai.
- **Pitch:** "Hard-coding aur SOQL bachane ke liye humne `Custom Metadata` ka `getAll()` cache use kiya, jisse admin code deployment ke bina limits change kar sakta hai ya migration user ke liye trigger bypass kar sakta hai."

### Card 3: Chunk-Safe Recursion & Parent Rollup

- **Signal:** "Child ke status change par Parent par count/sum update karna hai (Lookup relationship mein)."
- **3-Step Skeleton:** `After Trigger` -> `Filter only changed records (oldMap) + check Set<Id> recursion` -> `AggregateResult SOQL` -> `Default 0 if missing in Map` -> `Update Parent`.
- **Trap:** `static Boolean isFirstRun` use karne se 200 se zyada records hone par second chunk skip ho sakta hai. Last approved child delete/reject hone par `0` count handle na karna bhi parent rollup ko galat chhod sakta hai.
- **Pitch:** "200-record chunking safe rakhne ke liye maine `static Boolean` ki jagah `static Set<Id>` use kiya, aur `AggregateResult` ke saath missing keys ko `0` default kiya, taaki parent rollup hamesha accurate rahe."





