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
          "You can type it in, share a screenshot or receipt photo, or receive bank transactions through your own SePay account. Anything not recognized stays blank for you to complete.",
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
    scope:
      "Tallylane is in pre-release. This page describes how the current version of the app and website handle data. Updated 2 January 2027.",
    sections: [
      {
        title: "Signing in with Google",
        body: "The app requires sign-in. Google sends the server an identity token, which may include your name and email address. For user accounts, Tallylane stores only your Google account identifier, not your name, email or picture. By default, a sign-in session expires after 30 days.",
      },
      {
        title: "Data stored on the server",
        body: "Tasks, projects, documents, and the files and images attached to documents are stored on the Tallylane server. Automations you create or change are stored too, including their content and approval state. So are the transactions you enter, including amount, category, note, account, source and edit history. When you use an image to enter a transaction, it is read on your device; the server receives only a hash of the image and the fields you accept.",
      },
      {
        title: "Bank transactions through SePay",
        body: "If you set up SePay to send transaction notifications, the server stores each notification in full along with its normalized details: bank, account number, amounts, balance, transfer description, reference and time. Tallylane does not ask for bank passwords or one-time codes.",
      },
      {
        title: "Data on your device",
        body: "The app keeps your session tokens in the Keychain, a cached copy of server data and your preferences. Signing out clears the session and the cached copy, but keeps preferences.",
      },
      {
        title: "AI models",
        body: "When the device and language support it, Apple's on-device model processes what you enter to draft Automations and assist chat. The app has a Cloud AI option that is off by default. If you turn it on and the server offers it, the text you review is sent to the Tallylane API and the AI model provider named in the app. The release server does not currently offer it. Agent chat, and Automation conversations and run results, are kept only for the current session.",
      },
      {
        title: "Connected services",
        body: "If connections are enabled and you agree, Tallylane asks for read-only access to Google Drive or Google Calendar and stores the access token, encrypted, on the server. The current version does not yet read your files or calendar. You can remove access from your Google account.",
      },
      {
        title: "Where data is processed and how it is protected",
        body: "The API server runs on Vercel in Singapore, and the website also runs on Vercel. Infrastructure providers may log requests, and IP addresses are used to limit request rates. Apart from connection tokens, data has no application-level encryption and is not end-to-end encrypted, so Tallylane's operator can access it. The website uses no Tallylane analytics or cookies.",
      },
      {
        title: "Deleting data",
        body: "You can delete tasks, documents, attachments, Automations and transactions you entered. Deleting work and documents in Settings deletes them from the server too; a deletion marker without content remains. If removing an attachment fails, the file may stay on the server. You can delete your account in the app under Settings, Account, after signing in with Google again. That deletes the data stored for it, including bank transactions received from SePay. Records of the deletion itself, including hashed identifiers, and staff access logs remain, and copies may exist in backups. Single SePay transactions cannot be deleted, and your data is not deleted automatically after a period.",
      },
      {
        title: "Contact",
        body: "For questions or requests about privacy and your data, email lethanhtrung.trungle@gmail.com.",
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
