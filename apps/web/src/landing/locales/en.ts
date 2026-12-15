import type { Dictionary } from "../i18n";

export const en: Dictionary = {
  brand: "Tallylane",
  home: "Home",
  metadata: {
    title: "Tallylane — Forecast your spending before you spend",
    description:
      "A personal finance app that forecasts rent, utilities, and tuition through the end of the month, explains every figure, and suggests what to prepare before you spend.",
  },
  navigation: "Main navigation",
  skip: "Skip to main content",
  language: {
    switchLabel: "Switch language",
    english: "English",
    vietnamese: "Tiếng Việt",
  },
  demoAction: "Watch the video",
  forecastAction: "See the sample forecast",
  hero: {
    firstLine: "Know how much",
    quantity: "to set aside",
    secondLine: "before you spend.",
    description:
      "Tallylane looks ahead at what's coming — rent, utilities, tuition — explains every figure, and suggests what to prepare before you spend.",
    previewDescription:
      "Tallylane works out what to set aside for rent, utilities, and tuition, then shows where every number comes from.",
    captureAlt: (total: string) =>
      `Tallylane on iPhone with sample data. About ${total} expected to set aside for rent, tuition, electricity, and water. Parking is waiting for this period's amount.`,
  },
  demo: {
    title: "See Tallylane in action",
    captions: "Vietnamese",
    fallback: "Download the MP4",
    play: "Play the Tallylane demo video",
    unavailable: "The video can't play right now. You can download the MP4 instead.",
  },
  features: {
    title: "Features",
    headline: "Log one transaction. Understand your whole month.",
    description:
      "See Tallylane at work on iPhone and iPad with sample data: from a receipt photo to a forecast and the next thing to do.",
    play: "Play the demo",
    stop: "Stop the demo",
    unavailable: "The animation didn't load. You can try playing it again.",
    examples: [
      {
        id: "receipt",
        title: "Log transactions from a photo",
        description:
          "Pick a receipt photo and Tallylane reads it for you. Just check the amount and suggested direction before saving.",
        alt: "A sample receipt is read into an outgoing transaction of 73,500 VND.",
      },
      {
        id: "draft",
        title: "Finish a transaction draft",
        description:
          "An unfinished draft is surfaced at the right time: reopen it from the Work list, fill in what's missing, and confirm in one pass.",
        alt: "A 48,200 VND draft is categorized as spending and confirmed.",
      },
      {
        id: "search",
        title: "Find a transaction again",
        description:
          "Search by keyword and open the original transaction to see the amount, the source it came from, and the note — no guessing.",
        alt: "A search for rent opens the October transaction worth 3,200,000 VND.",
      },
      {
        id: "task",
        title: "Track the work",
        description:
          "Turn things that need attention into a clear list: create, follow the status, and mark it done once reconciled.",
        alt: "A rent reconciliation task moves to the done state.",
      },
      {
        id: "agent",
        title: "Ask the Agent for a draft",
        description:
          "Describe what you want automated. The Agent prepares a draft for you to review before approving.",
        alt: "The Agent receives a request to review grocery spending and shows a draft to approve.",
      },
      {
        id: "automation",
        title: "Approve and trial an automation",
        description:
          "Approve the draft, run it on sample data, and open each referenced transaction right from the Inbox.",
        alt: "A rent-tracking automation is approved, then its Inbox result shows three references.",
      },
    ],
  },
  forecast: {
    title: "Sample forecast",
    exampleLabel: "Sample data",
    horizon: "Now through the end of the month",
    total: "Expected to set aside",
    breakdown: "Upcoming expenses",
    sources: "See the forecast basis",
    missingNote: "Missing amounts are not counted in the forecast.",
    statuses: {
      known: "Confirmed",
      estimated: "Estimated",
      missing: "Needs input",
    },
    expenses: {
      rent: {
        label: "Rent",
        source: "The amount on the confirmed lease.",
      },
      tuition: {
        label: "Tuition",
        source: "The amount on the confirmed tuition notice.",
      },
      electricity: {
        label: "Electricity",
        source: "Estimated from previous months' bills.",
      },
      water: {
        label: "Water",
        source: "Estimated from previous months' bills.",
      },
      parking: {
        label: "Parking",
        source: "This period's amount or invoice still needs to be added.",
      },
    },
  },
  suggestion: {
    label: "Illustrative AI suggestion",
    title: "Cover rent and tuition first.",
    description: (knownTotal: string) =>
      `Confirmed amounts add up to ${knownTotal}. Once the utility bills arrive, update the actual figures so the forecast reflects what is still unpaid.`,
  },
  process: {
    title: "Three steps so the end of the month can't surprise you",
    steps: [
      {
        title: "See what's coming",
        description:
          "Tallylane gathers the expenses you know about and suggests recurring ones from the transaction history you provide.",
      },
      {
        title: "Understand the expected figure",
        description:
          "Every expense shows its basis: what is confirmed, what is estimated, and what is still missing data.",
      },
      {
        title: "Choose the next step",
        description:
          "Get suggestions that fit your situation and refresh the forecast as soon as new information arrives.",
      },
    ],
  },
  faq: {
    title: "Frequently asked questions",
    items: [
      {
        question: "What does the sample forecast count?",
        answer:
          "This example adds up what is still unpaid through the end of the month. Open “See the forecast basis” in the example to see each source and how it was estimated. Amounts already paid belong to the month's recorded spending.",
      },
      {
        question: "What if a bill hasn't arrived yet?",
        answer:
          "Tallylane can estimate from suitable data and shows its basis. An expense without enough data reads “Needs input” and leaves the amount blank.",
      },
      {
        question: "What does AI do in the forecast?",
        answer:
          "AI proposes recurring expenses with a basis, explains the figures, and suggests how to prepare. The total is calculated from checked amounts, and you decide what to do next.",
      },
      {
        question: "How do I get my data into Tallylane?",
        answer:
          "You can type it in, share a screenshot or receipt photo, import CSV, or use a configured Shortcut. Anything not recognized stays blank for you to complete.",
      },
    ],
  },
  release: {
    title: "Release information",
    availability: {
      unverified: "Release information will be published here.",
      prerelease: "Tallylane is in pre-release.",
      available: "Tallylane is available on the App Store.",
    },
    platform: {
      ios: (version: string) => `iPhone running iOS ${version} or later`,
      ipados: (version: string) => `iPad running iPadOS ${version} or later`,
    },
    feature: {
      "spending-forecast": "Spending forecast",
      "financial-suggestions": "Money management suggestions",
    },
    featurePreview: "Preview",
    storeAction: "View on the App Store",
  },
  backToTop: "Back to top",
  privacy: {
    title: "Data and privacy",
    scope: "This notice applies to the internal preview build of the Tallylane app.",
    sections: [
      {
        title: "Data on your device",
        body: "Tallylane keeps work, projects, documents, and preferences on the device. When you save a document with attachments, the app keeps a copy so you can open it again. Agent content stays within the session.",
      },
      {
        title: "Drafting Automations",
        body: "Apple's on-device model may process what you submit to draft an Automation when the device and language support it. This build uses sample data for transactions and forecasts.",
      },
      {
        title: "Optional diagnostics",
        body: "When you enable diagnostics, Tallylane counts a few technical events during the session. The app keeps the counts on the device and clears them when you turn the option off or close the app.",
      },
      {
        title: "Deleting data",
        body: "In Settings, under Privacy, you can delete personal work and documents, the main Agent history, and saved Shortcut data. These actions cover the app's data on the device. Original files and existing backups are managed where you keep them.",
      },
    ],
    home: "Back to Tallylane",
  },
  notFound: {
    title: "This page isn't here.",
    description: "Head back home to see the sample forecast.",
    home: "Go home",
  },
};
