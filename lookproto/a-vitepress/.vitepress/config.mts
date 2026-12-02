import { defineConfig } from "vitepress";

// Prototype A. srcDir is a converted copy of docs/ (prepare.mjs), with the new home page.
const guides = [
    { text: "The example game", link: "/guides/example-game" },
    { text: "Recipes", link: "/guides/recipes" },
    { text: "Studio and testing", link: "/guides/studio-and-testing" },
    { text: "Codecs for Roblox types", link: "/guides/roblox-codecs" },
    { text: "Deploying a format change", link: "/guides/deploying-a-format-change" },
    { text: "Troubleshooting", link: "/guides/troubleshooting" },
];
const concepts = [
    { text: "Order of execution", link: "/concepts/order-of-execution" },
    { text: "Sessions and the lease", link: "/concepts/sessions" },
    { text: "When value can move", link: "/concepts/moving-value" },
    { text: "Named operations", link: "/concepts/operations" },
    { text: "Modules as plug-ins", link: "/concepts/modules" },
    { text: "Writing a small module", link: "/concepts/writing-a-module" },
    { text: "What is promised", link: "/guarantees" },
    { text: "Compared with ProfileStore", link: "/comparison" },
];
const modules = [
    { text: "Receipts", link: "/modules/receipts" },
    { text: "Game passes", link: "/modules/game-passes" },
    { text: "Transfers and dropped items", link: "/modules/transfers" },
    { text: "Orders, holds and refunds", link: "/modules/orders" },
    { text: "Trades (hardening)", link: "/modules/trades" },
    { text: "Audit and switches (hardening)", link: "/modules/audit-and-switches" },
    { text: "Player text (hardening)", link: "/modules/player-text" },
];
const reference = [
    { text: "API", link: "/reference/api" },
    { text: "Options", link: "/reference/options" },
    { text: "Reasons", link: "/reference/reasons" },
];
const internals = [
    { text: "Requirements", link: "/requirements" },
    { text: "Design of the core", link: "/design" },
    { text: "The bench", link: "/bench" },
    { text: "Baseline, ProfileStore", link: "/bench-baseline" },
    { text: "Transfers, proof", link: "/transfers" },
    { text: "Immutability, a study", link: "/immutability" },
    { text: "Values, buffers and codecs", link: "/values" },
    { text: "Studio tests", link: "/studio" },
    { text: "Transactions, proof", link: "/transactions" },
];

export default defineConfig({
    title: "rbx-playerdata",
    description: "Player data for Roblox games that does not lose or duplicate what players own.",
    srcDir: "content",
    lastUpdated: false,
    themeConfig: {
        logo: "/logo.svg",
        nav: [
            { text: "Getting started", link: "/getting-started" },
            { text: "Guides", link: "/guides/example-game", activeMatch: "/(guides|concepts)/|/guarantees|/comparison" },
            { text: "Modules", link: "/modules/receipts", activeMatch: "/modules/" },
            { text: "Reference", link: "/reference/api", activeMatch: "/reference/" },
        ],
        sidebar: [
            { text: "Getting started", items: [{ text: "Build a small game", link: "/getting-started" }] },
            { text: "Guides", items: guides },
            { text: "Concepts", collapsed: true, items: concepts },
            { text: "Modules", items: modules },
            { text: "Reference", items: reference },
            { text: "Internals", collapsed: true, items: internals },
        ],
        socialLinks: [{ icon: "github", link: "https://github.com/rbx-dev-tools/rbx-playerdata" }],
        editLink: {
            pattern: "https://github.com/rbx-dev-tools/rbx-playerdata/edit/main/docs/:path",
            text: "Edit this page on GitHub",
        },
        search: { provider: "local" },
        outline: { level: [2, 3] },
        footer: {
            message: "Released under MPL-2.0. A community library, not affiliated with Roblox Corporation.",
        },
    },
});
