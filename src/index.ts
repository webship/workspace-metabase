/**
 * Metabase for Webship Workspace: a plugin for Metabase, business intelligence and dashboards.
 *
 * What the package carries is placed by the installer from the manifest: the builder in the sites folders, its
 * functions, argparse and machine files (the script that makes the admin through the setup API, connects the sample
 * database and makes or deactivates a user through the app's API, the sample's made-up data, a first feature) under
 * core/scripts/plugins/metabase/, and its AI items (ai/) in the AI folders. The builder runs Metabase from its
 * open-source image by digest, with the project's PostgreSQL as its application database (the core's own: its backup
 * is the core's dump), its admin made at the first start, its memory held, and no request elsewhere. The step pack
 * (@webship-js/metabase-steps) goes into the testing setup of such a project with the core's
 * `cmd-tools-testing.sh <project>`. What register() adds is what the assistant is told.
 *
 * Everything the dashboard is asked for goes through `api`; this package requires nothing from the dashboard's own
 * files, so it can be installed from npm and removed without a trace.
 */

import type { PluginApi } from '@webship.co/workspace-plugin-api';

/** The plugin's name, which its functions are named after. */
export const PLATFORM = 'metabase';

/** The commands the installer places in every sites folder. */
export const COMMANDS = ['cmd-metabase-project.sh'];

/** The agents the installer places in the AI Agents folder. */
export const AGENTS = ['metabase-builder', 'metabase-tester'];

/** The skill the installer places in the AI Skills folder (a folder each, with its SKILL.md). */
export const SKILLS = ['metabase-scenarios'];

/** The slash command the installer places in the AI Commands folder. */
export const AI_COMMANDS = ['metabase-test'];

/** The prompts the installer places in the AI Prompts folder: whole launch commands for a new session. */
export const PROMPTS = ['metabase-build-and-test', 'metabase-scenarios-for-a-project'];

/** What the assistant is told about Metabase in this workspace. */
export function assistantContext(): string {
  return [
    'Metabase (a plugin, @webship.co/workspace-metabase): its builder runs Metabase 0.65.8 from its open-source image (metabase/metabase,',
    'AGPL-3.0, never the commercial metabase-enterprise) by digest, with the project\'s PostgreSQL 17 as its application database, with',
    '`bash cmd-metabase-project.sh <name> --install` from a sites folder (dev, test, sandboxes, demos), at https://<name>.ddev.site. Its first',
    'start leaves its setup open to whoever comes first: the builder makes the admin admin@example.com at once through its setup API, with the',
    'password in <project>/.webship-metabase/admin-password, and connects a made-up sample database, "Allotment Society" (a SQLite file the',
    'builder writes). It is a Java server: its heap is set (-Xmx768m) under its container\'s cap of 1536 MB. Its anonymous tracking, update',
    'check, embedding and event collector are off, so it makes no request elsewhere. On DDEV Metabase runs as a service of the project and',
    'DDEV\'s nginx sends the project\'s address to it (its cookies Secure on https); `--runtime docker`, `podman` or `kubernetes` builds it',
    'there instead. Its application database is the core\'s PostgreSQL: the row\'s Backup and Restore dump and load it.',
    '`bash cmd-tools-add-users.sh <name> metabase` makes the user webship-viewer@example.com (not an admin; its password in .webship-metabase/).',
    '`bash cmd-tools-testing.sh <name>` sets up webship-js with the step pack @webship-js/metabase-steps: its steps sign in, ask SQL questions',
    'and count a table\'s rows, read the results, save questions, make dashboards and collections, make users, and remove what a scenario made.',
    `For building or fixing a Metabase project, hand over to the agent \`${AGENTS[0]}\`; for testing one, to \`${AGENTS[1]}\`.`,
    `The plugin also places the skill ${SKILLS.map((a) => `\`${a}\``).join(', ')} (the step pack's phrases) in ai-skills/,`,
    `the command ${AI_COMMANDS.map((a) => `\`/${a} <project>\``).join(', ')} in ai-commands/ and the prompts ${PROMPTS.map((a) => `\`${a}\``).join(' and ')} in ai-prompts/.`,
    'Never print or paste a password, a session cookie (metabase.SESSION, metabase.DEVICE) or an API session id.',
  ].join(' ');
}

export function register(api: PluginApi): void {
  api.addAssistantContext(assistantContext);
}
