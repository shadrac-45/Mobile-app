/* ==========================================================================
   Ember Bank — Installable Mobile Banking Prototype (Group 8, GCTU)
   Fictional HCI course prototype. No real backend, credentials, or funds.
   ========================================================================== */

(function (root) {
  "use strict";

  const DEMO_PIN = "1234";
  const RECOVERY_CODE = "482913";
  const OPENING_BALANCE = 4827.5;
  const OPENING_SAVINGS = 1650.0;
  const ACCOUNT_NUMBER = "1029384756";
  const SAVINGS_NUMBER = "2088449102";
  const ACCOUNT_NAME = "Everyday Account";
  const SAVINGS_NAME = "Ember Savings Vault";
  const BANK_NAME = "Ember Bank";

  const FICTIONAL_BANKS = [
    "Accra Trust Bank",
    "GoldCoast Commercial Bank",
    "Savannah Rural Bank",
  ];

  const VALID_RECIPIENTS = {
    "1000200030": { name: "Kofi Boateng", defaultBank: "Accra Trust Bank" },
    "2000300040": { name: "Ama Serwaa", defaultBank: "GoldCoast Commercial Bank" },
    "3000400050": { name: "Kwame Mensah", defaultBank: "Savannah Rural Bank" },
  };

  const BILL_CATEGORIES = [
    { id: "electricity", name: "Electricity", desc: "Prepaid and postpaid power meters" },
    { id: "water", name: "Water", desc: "Municipal water utility bills" },
    { id: "internet", name: "Internet", desc: "Home broadband and fibre plans" },
    { id: "other", name: "Education & services", desc: "Tuition, council rates and cable TV" },
  ];

  const BILL_PROVIDERS = {
    electricity: [
      { id: "volta-power", name: "Volta Power Co.", desc: "Prepaid & postpaid power", category: "electricity" },
      { id: "metro-grid", name: "MetroGrid Power", desc: "Urban electricity supply", category: "electricity" },
    ],
    water: [
      { id: "city-water", name: "City Water Services", desc: "Metro water utility", category: "water" },
      { id: "accra-water", name: "Accra Metro Water", desc: "Household water billing", category: "water" },
    ],
    internet: [
      { id: "fibernet", name: "FibreNet Services", desc: "High-speed home fibre", category: "internet" },
      { id: "coastal-fibre", name: "Coastal Fibre Broadband", desc: "Unlimited residential broadband", category: "internet" },
    ],
    other: [
      { id: "gctu-tuition", name: "GCTU Tuition Portal", desc: "Semester fees & academic dues", category: "other" },
      { id: "accra-council", name: "Accra City Council", desc: "Property rates & municipal permits", category: "other" },
      { id: "embertv", name: "EmberTV Cable", desc: "Monthly digital television packages", category: "other" },
    ],
  };

  const NETWORKS = ["AirtelEmber", "GoldTel Mobile"];
  const MOMO_WALLETS = ["AirtelEmber MoMo", "GoldTel Cash"];

  const DATA_BUNDLES = [
    { id: "b1", label: "1.5 GB", validity: "7 days", price: 12 },
    { id: "b2", label: "3.5 GB", validity: "14 days", price: 25 },
    { id: "b3", label: "6 GB", validity: "30 days", price: 40 },
    { id: "b4", label: "15 GB", validity: "30 days", price: 85 },
  ];

  const REGIONS = [
    "Greater Accra",
    "Ashanti",
    "Central",
    "Eastern",
    "Western",
    "Northern",
  ];

  const REPORT_REASONS = [
    "I did not make this payment",
    "I was charged the wrong amount",
    "I paid twice by mistake",
    "Service or goods were not delivered",
  ];

  /* ------------------------------------------------------------------------
     Pure Formatters, Lookups & Rules (Exported for Automated Testing)
     ------------------------------------------------------------------------ */

  function maskAccount(num) {
    const s = String(num || "");
    if (s.length < 4) return "••••";
    return `•••• ${s.slice(-4)}`;
  }

  function getFirstName(fullName) {
    const parts = String(fullName || "Alex Mensah").trim().split(/\s+/);
    return parts[0] || "Alex";
  }

  function formatNumberPlain(amount) {
    const num = Number(amount);
    if (!Number.isFinite(num)) return "0.00";
    return num.toLocaleString("en-US", {
      minimumFractionDigits: 2,
      maximumFractionDigits: 2,
    });
  }

  function formatMoney(amount) {
    return `GH₵ ${formatNumberPlain(Math.abs(Number(amount) || 0))}`;
  }

  function formatSignedMoney(amount, direction) {
    const prefix = direction === "in" ? "+" : "−";
    return `${prefix}${formatMoney(amount)}`;
  }

  function formatMoneyPartsHtml(amount) {
    const formatted = formatNumberPlain(Math.abs(Number(amount) || 0));
    const [whole, dec] = formatted.split(".");
    return `<span class="money-large tabular"><span class="money-currency">GH₵</span><span>${whole}</span><span class="money-decimals">.${dec}</span></span>`;
  }

  function calculateFee(kind, amount) {
    const val = Number(amount) || 0;
    if (kind === "transfer") {
      return val <= 500 ? 1.0 : 2.5;
    }
    if (kind === "bill") return 2.0;
    return 0.0;
  }

  function calculateLoanQuote(principal, months) {
    const p = Number(principal) || 0;
    const m = Math.max(1, Number(months) || 3);
    const monthlyRate = 0.018; // 1.8% flat monthly demo rate
    const interest = Math.round(p * monthlyRate * m * 100) / 100;
    const totalRepay = Math.round((p + interest) * 100) / 100;
    const monthly = Math.round((totalRepay / m) * 100) / 100;
    return { principal: p, months: m, interest, totalRepay, monthly };
  }

  function lookupRecipient(accountDigits, bankName, channel = "bank", currentCustomerName = "Alex Mensah") {
    const clean = String(accountDigits || "").replace(/\D/g, "");
    if (channel === "momo") {
      if (clean.length !== 10 || !clean.startsWith("0")) return { found: false };
      const known = lookupCustomerRef(clean, currentCustomerName);
      if (known.found) {
        return {
          found: true,
          accountNumber: clean,
          name: known.name,
          bank: bankName || MOMO_WALLETS[0],
        };
      }
      return {
        found: true,
        accountNumber: clean,
        name: "Verified MoMo Wallet",
        bank: bankName || MOMO_WALLETS[0],
      };
    }
    const rec = VALID_RECIPIENTS[clean];
    if (!rec) return { found: false };
    return {
      found: true,
      accountNumber: clean,
      name: rec.name,
      bank: bankName || rec.defaultBank,
    };
  }

  function lookupCustomerRef(refDigits, currentCustomerName) {
    const clean = String(refDigits || "").replace(/\D/g, "");
    if (clean === "0542871934") return { found: true, name: "Ama Boateng", ref: clean };
    if (clean === "0245550101") {
      return { found: true, name: currentCustomerName || "Alex Mensah", ref: clean };
    }
    if (clean === "0207770202") return { found: true, name: "Yaw Darko", ref: clean };
    return { found: false, ref: clean };
  }

  function resolveAutomaticOutcome(kind, providerName, simulatorMode = "auto") {
    if (simulatorMode === "drop_after_pin") return "pending_connection_lost";
    if (simulatorMode === "failed_not_deducted") return "failed_not_deducted";
    if (simulatorMode === "failed_deducted") return "failed_deducted";
    if (kind === "bill") {
      if (providerName === "City Water Services") return "pending";
      if (providerName === "FibreNet Services") return "failed_not_deducted";
    }
    return "success";
  }

  function validateTransferAmount(amountRaw, availableBalance) {
    const val = Number(amountRaw);
    if (!Number.isFinite(val) || val <= 0) {
      return {
        valid: false,
        fee: 1.0,
        total: 0,
        reason: "Enter an amount greater than zero to continue.",
      };
    }
    const rounded = Math.round(val * 100) / 100;
    const fee = calculateFee("transfer", rounded);
    const total = Math.round((rounded + fee) * 100) / 100;
    if (total > Number(availableBalance)) {
      return {
        valid: false,
        fee,
        total,
        reason: "That is more than your available balance once the fee is added.",
      };
    }
    return { valid: true, amount: rounded, fee, total, reason: "" };
  }

  function validateBillAmount(amountRaw, availableBalance) {
    const val = Number(amountRaw);
    const fee = calculateFee("bill", val);
    if (!Number.isFinite(val) || val <= 0) {
      return {
        valid: false,
        fee,
        total: 0,
        reason: "Enter an amount greater than zero to continue.",
      };
    }
    const rounded = Math.round(val * 100) / 100;
    const total = Math.round((rounded + fee) * 100) / 100;
    if (total > Number(availableBalance)) {
      return {
        valid: false,
        fee,
        total,
        reason: "That is more than your available balance once the fee is added.",
      };
    }
    return { valid: true, amount: rounded, fee, total, reason: "" };
  }

  function validateAirtimeInput(phoneRaw, amountRaw, availableBalance) {
    const digits = String(phoneRaw || "").replace(/\D/g, "");
    if (digits.length !== 10 || !digits.startsWith("0")) {
      return {
        valid: false,
        fee: 0,
        total: 0,
        reason: "Enter a 10-digit mobile number starting with 0.",
      };
    }
    const val = Number(amountRaw);
    if (!Number.isFinite(val) || val <= 0) {
      return {
        valid: false,
        fee: 0,
        total: 0,
        reason: "Enter an amount greater than zero to continue.",
      };
    }
    const rounded = Math.round(val * 100) / 100;
    if (rounded > Number(availableBalance)) {
      return {
        valid: false,
        fee: 0,
        total: rounded,
        reason: "That is more than your available balance.",
      };
    }
    return { valid: true, phone: digits, amount: rounded, fee: 0, total: rounded, reason: "" };
  }

  function filterHistoryTransactions(transactions, { query = "", type = "all", status = "all" } = {}) {
    const q = String(query || "").trim().toLowerCase();
    return transactions.filter((tx) => {
      if (type !== "all" && tx.type !== type) return false;
      if (status !== "all" && tx.status !== status) return false;
      if (!q) return true;
      return (
        tx.name.toLowerCase().includes(q) ||
        tx.typeLabel.toLowerCase().includes(q) ||
        tx.ref.toLowerCase().includes(q) ||
        (tx.bank && tx.bank.toLowerCase().includes(q)) ||
        (tx.accountMasked && tx.accountMasked.toLowerCase().includes(q))
      );
    });
  }

  function createInitialTransactions() {
    return [
      {
        id: "tx-1",
        ref: "NB-TXN-88412",
        name: "QuickMart Online",
        type: "payment",
        typeLabel: "Card payment",
        direction: "out",
        amount: 320.0,
        fee: 0,
        total: 320.0,
        status: "Successful",
        date: "Today, 09:15",
        group: "Today",
        isUnfamiliar: true,
        refreshCount: 0,
      },
      {
        id: "tx-2",
        ref: "NB-TXN-88390",
        name: "Meridian Payroll",
        type: "received",
        typeLabel: "Received",
        direction: "in",
        amount: 1200.0,
        fee: 0,
        total: 1200.0,
        status: "Successful",
        date: "Today, 08:02",
        group: "Today",
        refreshCount: 0,
      },
      {
        id: "tx-3",
        ref: "NB-TXN-88241",
        name: "Volta Power Co.",
        type: "payment",
        typeLabel: "Electricity bill",
        direction: "out",
        amount: 150.0,
        fee: 2.0,
        total: 152.0,
        status: "Pending",
        date: "Yesterday, 16:40",
        group: "This week",
        categoryName: "Electricity",
        accountTypeOrPlan: "Prepaid",
        customerRefLabel: "Meter number",
        customerRefMasked: "•••• 1934",
        customerName: "Ama Boateng",
        refreshCount: 0,
      },
      {
        id: "tx-4",
        ref: "NB-TXN-87905",
        name: "Kofi Boateng",
        type: "transfer",
        typeLabel: "Transfer",
        direction: "out",
        amount: 200.0,
        fee: 1.0,
        total: 201.0,
        status: "Successful",
        date: "Mon, 11:20",
        group: "Earlier",
        bank: "Accra Trust Bank",
        accountNumber: "1000200030",
        accountMasked: "•••• 0030",
        note: "Shared groceries",
        refreshCount: 0,
      },
    ];
  }

  function createInitialAlerts() {
    return [
      {
        id: "al-1",
        kind: "unfamiliar",
        title: "Unfamiliar debit of GH₵ 320.00",
        subtitle: "QuickMart Online · Today, 09:15",
        txId: "tx-1",
        unread: true,
        resolved: false,
      },
      {
        id: "al-2",
        kind: "pending",
        title: "Volta Power Co. is pending",
        subtitle: "Do not repeat it. Tap to track.",
        txId: "tx-3",
        unread: true,
        resolved: false,
      },
    ];
  }

  function escapeHtml(text) {
    return String(text ?? "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
  }

  function initialsOf(name) {
    return String(name || "")
      .trim()
      .split(/\s+/)
      .slice(0, 2)
      .map((p) => p[0]?.toUpperCase() || "")
      .join("");
  }

  function generateRef(prefix = "NB-TXN") {
    const num = Math.floor(10000 + Math.random() * 89999);
    return `${prefix}-${num}`;
  }

  /* ------------------------------------------------------------------------
     SVG Icon Set (2px stroke, crisp and consistent)
     ------------------------------------------------------------------------ */
  const ICONS = {
    lock: '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/></svg>',
    bell: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M18 8a6 6 0 0 0-12 0c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/></svg>',
    headset: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 13v-1a8 8 0 0 1 16 0v1"/><path d="M4 14a2 2 0 0 0 2 2h1v-5H6a2 2 0 0 0-2 2zM20 14a2 2 0 0 1-2 2h-1v-5h1a2 2 0 0 1 2 2z"/><path d="M18 16v2a3 3 0 0 1-3 3h-3"/></svg>',
    copy: '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="9" y="9" width="11" height="11" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>',
    eye: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M2 12s3.5-6 10-6 10 6 10 6-3.5 6-10 6-10-6-10-6z"/><circle cx="12" cy="12" r="3"/></svg>',
    eyeOff: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 3l18 18M10.6 10.6a3 3 0 0 0 4.2 4.2M9.9 5.2A10.7 10.7 0 0 1 12 5c6.5 0 10 7 10 7a16.8 16.8 0 0 1-3.2 4.2M6.5 6.8C4 8.6 2 12 2 12s3.5 7 10 7a9.7 9.7 0 0 0 4.3-1"/></svg>',
    send: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12h14M13 6l6 6-6 6"/></svg>',
    receive: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14M6 13l6 6 6-6"/></svg>',
    bills: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 3h12v18l-3-2-3 2-3-2-3 2V3zM9 8h6M9 12h6M9 16h4"/></svg>',
    airtime: '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="7" y="2.5" width="10" height="19" rx="2"/><path d="M11 18h2"/></svg>',
    card: '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="2.5" y="5" width="19" height="14" rx="2.5"/><path d="M2.5 10h19M6.5 15h4"/></svg>',
    tick: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 13l4 4L19 7"/></svg>',
    clock: '<svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></svg>',
    cross: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M18 6L6 18M6 6l12 12"/></svg>',
    info: '<svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M12 11v5"/><circle cx="12" cy="8" r="0.8" fill="currentColor" stroke="none"/></svg>',
    warn: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3L2.5 20h19L12 3z"/><path d="M12 10v4"/><circle cx="12" cy="17" r="0.8" fill="currentColor" stroke="none"/></svg>',
    chevron: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9 6l6 6-6 6"/></svg>',
    backspace: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M21 6H9l-6 6 6 6h12a1 1 0 0 0 1-1V7a1 1 0 0 0-1-1z"/><path d="M16 10l-4 4M12 10l4 4"/></svg>',
    fingerprint: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 11a2 2 0 0 1 2 2c0 3-1 5-2 7"/><path d="M8 12a4 4 0 0 1 8 0c0 3-.5 5.5-1.5 8"/><path d="M5.5 11a6.5 6.5 0 0 1 13 0c0 2.5-.4 5-1.2 7.5"/><path d="M12 3a9 9 0 0 1 9 9"/></svg>',
    filter: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 6h16M7 12h10M10 18h4"/></svg>',
    download: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 4v11M7 11l5 5 5-5M5 20h14"/></svg>',
    share: '<svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="18" cy="5" r="2.5"/><circle cx="6" cy="12" r="2.5"/><circle cx="18" cy="19" r="2.5"/><path d="M8.3 10.9l7.4-4.6M8.3 13.1l7.4 4.6"/></svg>',
    plus: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14M5 12h14"/></svg>',
  };

  /* ------------------------------------------------------------------------
     Browser Prototype Controller
     ------------------------------------------------------------------------ */
  if (typeof document !== "undefined") {
    // Register offline-capable PWA Service Worker
    if ("serviceWorker" in navigator) {
      window.addEventListener("load", () => {
        navigator.serviceWorker.register("./sw.js").catch(() => {});
      });
    }

    let deferredInstallPrompt = null;
    window.addEventListener("beforeinstallprompt", (e) => {
      e.preventDefault();
      deferredInstallPrompt = e;
      const btn = document.getElementById("installAppBtn");
      if (btn) btn.textContent = "Install Ember Bank App";
    });
    window.addEventListener("appinstalled", () => {
      deferredInstallPrompt = null;
      showToast("Ember Bank installed on your device");
    });

    function createInitialState() {
      return {
        screen: "welcome",
        historyStack: [],
        welcomeAnimate: true,
        signedIn: false,

        user: {
          fullName: "Alex Mensah",
          mobile: "0245550101",
          email: "alex.mensah@emberbank.demo",
          region: "Greater Accra",
          accountName: ACCOUNT_NAME,
          accountNumber: ACCOUNT_NUMBER,
          pin: DEMO_PIN,
        },

        // Accounts (Everyday + Ember Savings Vault)
        activeAccountTab: "everyday", // everyday | savings
        balance: OPENING_BALANCE,
        savingsBalance: OPENING_SAVINGS,
        balanceHidden: false,
        autoSaveRoundUp: false,

        // Virtual Card State
        card: {
          frozen: false,
          onlinePayments: true,
          contactless: true,
          dailyLimit: 1500,
        },

        // Banking Offers Interactive State
        loanDraft: {
          amount: 1000,
          months: 6,
          activeLoanRef: null,
        },
        savingsDraft: {
          goal: "Tuition Fund",
          amount: 100,
        },

        // Receive & Request Money State
        receiveMode: "details", // details | request
        receiveRevealed: false,
        requestAmount: "",
        requestNote: "",
        profileRevealed: false,

        signinPin: "",
        signinAttemptsLeft: 3,
        signinError: "",

        createAcct: {
          step: 1,
          fullName: "",
          mobile: "",
          region: "Greater Accra",
          consent: false,
          pin1: "",
          pin2: "",
          phase: "first",
          error: "",
        },

        resetPin: {
          step: 1,
          mobile: "0245550101",
          code: "",
          pin1: "",
          pin2: "",
          phase: "first",
          error: "",
        },

        savedRecipients: [
          { name: "Kofi Boateng", bank: "Accra Trust Bank", accountNumber: "1000200030" },
          { name: "Ama Serwaa", bank: "GoldCoast Commercial Bank", accountNumber: "2000300040" },
        ],

        transactions: createInitialTransactions(),
        alerts: createInitialAlerts(),
        requests: [],

        transferSearch: "",
        historyQuery: "",
        historyFilter: { type: "all", status: "all" },
        historyFilterDraft: { type: "all", status: "all" },

        activeTxId: null,
        activeAlertId: null,
        activeRequestId: null,

        reportDraft: {
          txId: null,
          reason: "",
          error: "",
        },

        flow: {
          kind: "transfer", // transfer | bill | airtime
          channel: "bank", // bank | momo
          bank: "",
          accountDigits: "",
          recipientFound: null,
          categoryId: "electricity",
          provider: null,
          optionChip: "",
          customerDigits: "",
          customerLookup: null,
          network: NETWORKS[0],
          airtimeMode: "airtime", // airtime | data
          selectedBundleId: DATA_BUNDLES[1].id,
          phoneDigits: "",
          amountStr: "",
          note: "",
          fee: 0,
          total: 0,
          pinInput: "",
          pinError: "",
          connectionError: "",
          processingStep: 1,
          outcome: null,
          resultTxId: null,
        },

        theme: "light",
        textScale: "1",
        reduceTransparency: false,
        reduceMotion: false,
        hideBalanceOnSignin: false,
        alertsEnabled: true,
        changePin: {
          step: "current",
          current: "",
          new1: "",
          new2: "",
          error: "",
        },

        simulatorOutcome: "auto",
        toastMsg: "",
      };
    }

    let state = createInitialState();
    let toastTimer = null;
    let revealTimer = null;
    let processingTimers = [];
    let lastFocusBeforeOverlay = null;

    const els = {
      phoneFrame: document.getElementById("phoneFrame"),
      statusBar: document.getElementById("statusBar"),
      statusDemoBtn: document.getElementById("statusDemoBtn"),
      topHeader: document.getElementById("topHeader"),
      headerBackBtn: document.getElementById("headerBackBtn"),
      headerTitle: document.getElementById("headerTitle"),
      headerSubtitle: document.getElementById("headerSubtitle"),
      headerRight: document.getElementById("headerRight"),
      screenMain: document.getElementById("screenMain"),
      toastHost: document.getElementById("toastHost"),
      bottomNav: document.getElementById("bottomNav"),
      srAnnouncer: document.getElementById("srAnnouncer"),
      dialogBackdrop: document.getElementById("dialogBackdrop"),
      dialogTitle: document.getElementById("dialogTitle"),
      dialogDesc: document.getElementById("dialogDesc"),
      dialogActions: document.getElementById("dialogActions"),
      sheetBackdrop: document.getElementById("sheetBackdrop"),
      sheetTitle: document.getElementById("sheetTitle"),
      sheetBody: document.getElementById("sheetBody"),
      sheetFooter: document.getElementById("sheetFooter"),
      sheetCloseBtn: document.getElementById("sheetCloseBtn"),
      demoThemeToggle: document.getElementById("demoThemeToggle"),
      demoUserName: document.getElementById("demoUserName"),
      demoSelfLookupName: document.getElementById("demoSelfLookupName"),
      demoPinValue: document.getElementById("demoPinValue"),
      demoOutcomeSelect: document.getElementById("demoOutcomeSelect"),
      demoBgBtn: document.getElementById("demoBgBtn"),
      demoMotionToggle: document.getElementById("demoMotionToggle"),
      demoResetBtn: document.getElementById("demoResetBtn"),
      installAppBtn: document.getElementById("installAppBtn"),
    };

    function announce(msg) {
      els.srAnnouncer.textContent = "";
      requestAnimationFrame(() => {
        els.srAnnouncer.textContent = msg;
      });
    }

    function showToast(msg, ms = 3400) {
      if (toastTimer) clearTimeout(toastTimer);
      state.toastMsg = msg;
      renderToast();
      if (ms > 0) {
        toastTimer = setTimeout(() => {
          state.toastMsg = "";
          renderToast();
        }, ms);
      }
    }

    function renderToast() {
      if (!state.toastMsg) {
        els.toastHost.innerHTML = "";
        return;
      }
      els.toastHost.innerHTML = `
        <div class="toast-pill">
          ${ICONS.tick}
          <span>${escapeHtml(state.toastMsg)}</span>
        </div>
      `;
    }

    function clearRevealTimer() {
      if (revealTimer) {
        clearTimeout(revealTimer);
        revealTimer = null;
      }
      state.receiveRevealed = false;
      state.profileRevealed = false;
    }

    function clearProcessingTimers() {
      processingTimers.forEach((id) => clearTimeout(id));
      processingTimers = [];
    }

    function syncThemeAndDisplayAttrs() {
      document.body.dataset.theme = state.theme;
      els.phoneFrame.dataset.theme = state.theme;
      els.phoneFrame.dataset.reduceTransparency = String(state.reduceTransparency);
      els.phoneFrame.dataset.reduceMotion = String(state.reduceMotion);
      els.phoneFrame.style.setProperty("--text-scale", state.textScale);

      if (els.demoThemeToggle) {
        els.demoThemeToggle.setAttribute("aria-pressed", String(state.theme === "dark"));
        els.demoThemeToggle.textContent = state.theme === "dark" ? "Light mode" : "Dark mode";
      }
      els.demoMotionToggle?.setAttribute("aria-pressed", String(state.reduceMotion));
      if (els.demoUserName) els.demoUserName.textContent = state.user.fullName;
      if (els.demoSelfLookupName) els.demoSelfLookupName.textContent = state.user.fullName;
      if (els.demoPinValue) els.demoPinValue.textContent = state.user.pin;
      if (els.demoOutcomeSelect) els.demoOutcomeSelect.value = state.simulatorOutcome;
    }

    function triggerInstallFlow() {
      if (deferredInstallPrompt) {
        deferredInstallPrompt.prompt();
        deferredInstallPrompt.userChoice.then((choice) => {
          if (choice.outcome === "accepted") showToast("Installing Ember Bank…");
          deferredInstallPrompt = null;
        });
        return;
      }
      openSheet({
        title: "Install Ember Bank app",
        bodyHtml: `
          <div class="stack">
            <p class="caption">Install Ember Bank as a temporary standalone app for your class presentation. You can uninstall it anytime after presenting.</p>
            <div class="summary-card">
              <div class="summary-row"><span class="summary-label">Chrome / Edge (Desktop)</span><span class="summary-val">Click the install icon in the address bar</span></div>
              <div class="summary-row"><span class="summary-label">Android (Chrome)</span><span class="summary-val">Menu (⋮) → Install app</span></div>
              <div class="summary-row"><span class="summary-label">iPhone (Safari)</span><span class="summary-val">Share → Add to Home Screen</span></div>
            </div>
            <div class="notice notice--info">
              ${ICONS.info}
              <span>Tip: Once installed, tap <strong>Demo</strong> at the top-right status bar to control network drops or reset data during your presentation.</span>
            </div>
          </div>
        `,
        footerHtml: `<button type="button" class="btn btn--primary" id="sheetDoneInstallBtn">Got it</button>`,
        stackFooter: true,
        onBind: () => {
          document.getElementById("sheetDoneInstallBtn")?.addEventListener("click", closeSheet);
        },
      });
    }

    function go(screen, { push = true, replace = false } = {}) {
      if (push && !replace && state.screen !== screen) {
        state.historyStack.push(state.screen);
      }
      if (screen !== "receive") state.receiveRevealed = false;
      if (screen !== "profile-info") state.profileRevealed = false;
      state.screen = screen;
      render();
      els.screenMain.scrollTop = 0;
      els.screenMain.focus();
    }

    function goBack() {
      if (state.screen === "send-check") return go("send-recipient", { push: false });
      if (state.screen === "send-amount") return go("send-check", { push: false });
      if (state.screen === "send-review") return go("send-amount", { push: false });
      if (state.screen === "choose-bank") return go("send-recipient", { push: false });
      if (state.screen === "bills-provider") return go("bills-category", { push: false });
      if (state.screen === "bills-details") return go("bills-provider", { push: false });
      if (state.screen === "bills-amount") return go("bills-details", { push: false });
      if (state.screen === "bills-review") return go("bills-amount", { push: false });
      if (state.screen === "airtime-review") return go("airtime-details", { push: false });
      if (state.screen === "confirm-pin") {
        if (state.flow.kind === "transfer") return go("send-review", { push: false });
        if (state.flow.kind === "bill") return go("bills-review", { push: false });
        return go("airtime-review", { push: false });
      }
      if (state.screen === "result") return go("home", { push: false });

      const prev = state.historyStack.pop();
      go(prev || (state.signedIn ? "home" : "welcome"), { push: false });
    }

    /* ----------------------------------------------------------------------
       Overlays: Glass Dialog & Flexible Glass Bottom Sheet
       ---------------------------------------------------------------------- */
    function openDialog({ title, desc, buttons }) {
      lastFocusBeforeOverlay = document.activeElement;
      els.dialogTitle.textContent = title;
      els.dialogDesc.textContent = desc;
      els.dialogActions.innerHTML = "";
      buttons.forEach((b) => {
        const btn = document.createElement("button");
        btn.type = "button";
        btn.className = `btn ${b.cls || "btn--secondary"}`;
        btn.textContent = b.label;
        btn.addEventListener("click", () => {
          closeDialog();
          b.onClick?.();
        });
        els.dialogActions.appendChild(btn);
      });
      els.dialogBackdrop.hidden = false;
      els.dialogActions.querySelector("button")?.focus();
    }

    function closeDialog() {
      els.dialogBackdrop.hidden = true;
      if (lastFocusBeforeOverlay && typeof lastFocusBeforeOverlay.focus === "function") {
        lastFocusBeforeOverlay.focus();
      }
    }

    function openSheet({ title, bodyHtml, footerHtml = "", stackFooter = false, onBind }) {
      lastFocusBeforeOverlay = document.activeElement;
      els.sheetTitle.textContent = title;
      els.sheetBody.innerHTML = bodyHtml;
      els.sheetFooter.className = stackFooter ? "sheet-footer--stack" : "sheet-footer";
      els.sheetFooter.innerHTML = footerHtml;
      els.sheetFooter.hidden = !footerHtml;
      els.sheetBackdrop.hidden = false;
      onBind?.();
      els.sheetCloseBtn.focus();
    }

    function closeSheet() {
      els.sheetBackdrop.hidden = true;
      if (lastFocusBeforeOverlay && typeof lastFocusBeforeOverlay.focus === "function") {
        lastFocusBeforeOverlay.focus();
      }
    }

    function openCancelPaymentDialog() {
      const noun =
        state.flow.kind === "transfer"
          ? "transfer"
          : state.flow.kind === "bill"
          ? "payment"
          : "purchase";
      openDialog({
        title: `Cancel this ${noun}?`,
        desc: "Nothing has been sent. Your details will be cleared.",
        buttons: [
          { label: "Keep going", cls: "btn--primary" },
          {
            label: `Cancel ${noun}`,
            cls: "btn--secondary",
            onClick: () => {
              resetFlow();
              state.historyStack = [];
              go("home", { push: false });
            },
          },
        ],
      });
    }

    /* ----------------------------------------------------------------------
       Interactive Rich Glass Sheets (Fewer Screens, More Real Banking Options)
       ---------------------------------------------------------------------- */

    function openCardControlsSheet() {
      const c = state.card;
      openSheet({
        title: "Ember Virtual Card",
        bodyHtml: `
          <div class="stack">
            <div class="virtual-card ${c.frozen ? "virtual-card--frozen" : ""}">
              <div class="row-between">
                <span style="font-weight:600; font-size:0.95em;">Ember Bank</span>
                <span class="status-chip ${c.frozen ? "status-chip--failed" : "status-chip--success"}">
                  ${c.frozen ? ICONS.lock : ICONS.tick}
                  <span>${c.frozen ? "Frozen" : "Active"}</span>
                </span>
              </div>
              <div class="vcard-chip" aria-hidden="true"></div>
              <div class="vcard-num tabular">•••• •••• •••• 4756</div>
              <div class="row-between" style="font-size:0.84em;">
                <div>
                  <span style="opacity:0.8; display:block; font-size:0.78em;">Cardholder</span>
                  <strong>${escapeHtml(state.user.fullName.toUpperCase())}</strong>
                </div>
                <div style="text-align:right;">
                  <span style="opacity:0.8; display:block; font-size:0.78em;">Expires</span>
                  <strong class="tabular">08/29</strong>
                </div>
              </div>
            </div>

            <div class="solid-card">
              ${renderSwitchRow({
                id: "cardFreezeSw",
                title: "Freeze card",
                sub: c.frozen ? "Card purchases are blocked" : "Block card temporarily if misplaced",
                checked: c.frozen,
              })}
              ${renderSwitchRow({
                id: "cardOnlineSw",
                title: "Online & international payments",
                sub: "Allow e-commerce and subscriptions",
                checked: c.onlinePayments,
              })}
              ${renderSwitchRow({
                id: "cardContactlessSw",
                title: "Contactless tap-to-pay",
                sub: "NFC mobile and card taps",
                checked: c.contactless,
              })}
            </div>

            <div class="field">
              <span class="field-label">Daily spending limit</span>
              <div class="chip-row">
                ${[500, 1500, 3000]
                  .map(
                    (lim) =>
                      `<button type="button" class="chip" data-card-lim="${lim}" aria-pressed="${c.dailyLimit === lim}">GH₵ ${lim.toLocaleString()}</button>`
                  )
                  .join("")}
              </div>
            </div>
          </div>
        `,
        footerHtml: `<button type="button" class="btn btn--primary" id="cardSheetDoneBtn">Done</button>`,
        stackFooter: true,
        onBind: () => {
          document.getElementById("cardFreezeSw")?.addEventListener("click", () => {
            c.frozen = !c.frozen;
            showToast(c.frozen ? "Virtual card frozen" : "Virtual card active");
            render();
            openCardControlsSheet();
          });
          document.getElementById("cardOnlineSw")?.addEventListener("click", () => {
            c.onlinePayments = !c.onlinePayments;
            openCardControlsSheet();
          });
          document.getElementById("cardContactlessSw")?.addEventListener("click", () => {
            c.contactless = !c.contactless;
            openCardControlsSheet();
          });
          els.sheetBody.querySelectorAll("[data-card-lim]").forEach((btn) => {
            btn.addEventListener("click", () => {
              c.dailyLimit = Number(btn.dataset.cardLim);
              showToast(`Daily limit set to ${formatMoney(c.dailyLimit)}`);
              openCardControlsSheet();
            });
          });
          document.getElementById("cardSheetDoneBtn")?.addEventListener("click", closeSheet);
        },
      });
    }

    function openLoanOfferSheet() {
      const l = state.loanDraft;
      const q = calculateLoanQuote(l.amount, l.months);
      openSheet({
        title: "Ember Flex Loan",
        bodyHtml: `
          <div class="stack">
            <p class="caption">Pre-approved personal credit with transparent interest shown before you accept (demo).</p>
            <div class="field">
              <span class="field-label">Loan amount</span>
              <div class="chip-row">
                ${[500, 1000, 1500, 2500]
                  .map(
                    (a) =>
                      `<button type="button" class="chip" data-loan-amt="${a}" aria-pressed="${l.amount === a}">GH₵ ${a.toLocaleString()}</button>`
                  )
                  .join("")}
              </div>
            </div>
            <div class="field">
              <span class="field-label">Repayment period</span>
              <div class="chip-row">
                ${[3, 6, 12]
                  .map(
                    (m) =>
                      `<button type="button" class="chip" data-loan-mo="${m}" aria-pressed="${l.months === m}">${m} months</button>`
                  )
                  .join("")}
              </div>
            </div>
            <div class="summary-card">
              <div class="summary-row"><span class="summary-label">Monthly repayment</span><span class="summary-val tabular">${escapeHtml(formatMoney(q.monthly))}</span></div>
              <div class="summary-row"><span class="summary-label">Interest (1.8% / month)</span><span class="summary-val tabular">${escapeHtml(formatMoney(q.interest))}</span></div>
              <div class="summary-total-row">
                <span class="summary-total-label">Total to repay</span>
                <span class="summary-total-val tabular">${escapeHtml(formatMoney(q.totalRepay))}</span>
              </div>
            </div>
          </div>
        `,
        footerHtml: `<button type="button" class="btn btn--primary" id="loanApplyBtn">Accept & Credit ${escapeHtml(formatMoney(q.principal))}</button>`,
        stackFooter: true,
        onBind: () => {
          els.sheetBody.querySelectorAll("[data-loan-amt]").forEach((btn) => {
            btn.addEventListener("click", () => {
              l.amount = Number(btn.dataset.loanAmt);
              openLoanOfferSheet();
            });
          });
          els.sheetBody.querySelectorAll("[data-loan-mo]").forEach((btn) => {
            btn.addEventListener("click", () => {
              l.months = Number(btn.dataset.loanMo);
              openLoanOfferSheet();
            });
          });
          document.getElementById("loanApplyBtn")?.addEventListener("click", () => {
            const ref = generateRef("NB-LN");
            l.activeLoanRef = ref;
            state.balance = Math.round((state.balance + q.principal) * 100) / 100;
            state.transactions.unshift({
              id: `tx-${Date.now()}`,
              ref,
              name: "Ember Flex Loan",
              type: "received",
              typeLabel: `${q.months}-month loan credit`,
              direction: "in",
              amount: q.principal,
              fee: 0,
              total: q.principal,
              status: "Successful",
              date: "Today, 09:42",
              group: "Today",
              refreshCount: 0,
            });
            closeSheet();
            showToast(`${formatMoney(q.principal)} credited (${ref})`);
            render();
          });
        },
      });
    }

    function openSavingsTopUpSheet() {
      const sd = state.savingsDraft;
      const canSave = sd.amount > 0 && sd.amount <= state.balance;
      openSheet({
        title: "Ember Savings Vault (14.5% p.a.)",
        bodyHtml: `
          <div class="stack">
            <div class="summary-card">
              <div class="summary-row"><span class="summary-label">Vault balance</span><span class="summary-val tabular">${escapeHtml(formatMoney(state.savingsBalance))}</span></div>
              <div class="summary-row"><span class="summary-label">Available in Everyday</span><span class="summary-val tabular">${escapeHtml(formatMoney(state.balance))}</span></div>
            </div>
            <div class="field">
              <span class="field-label">Goal</span>
              <div class="chip-row">
                ${["Tuition Fund", "New Laptop", "Emergency Vault"]
                  .map(
                    (g) =>
                      `<button type="button" class="chip" data-sav-goal="${g}" aria-pressed="${sd.goal === g}">${g}</button>`
                  )
                  .join("")}
              </div>
            </div>
            <div class="field">
              <span class="field-label">Move from Everyday Account</span>
              <div class="chip-row">
                ${[50, 100, 250, 500]
                  .map(
                    (a) =>
                      `<button type="button" class="chip" data-sav-amt="${a}" aria-pressed="${sd.amount === a}">GH₵ ${a}</button>`
                  )
                  .join("")}
              </div>
            </div>
            <div class="solid-card">
              ${renderSwitchRow({
                id: "roundUpSw",
                title: "Auto-save round-ups",
                sub: "Save GH₵ 2.00 to vault on every outgoing payment",
                checked: state.autoSaveRoundUp,
              })}
            </div>
          </div>
        `,
        footerHtml: `<button type="button" class="btn btn--primary" id="savConfirmBtn" ${canSave ? "" : "disabled"}>Move ${escapeHtml(formatMoney(sd.amount))} to Vault</button>`,
        stackFooter: true,
        onBind: () => {
          els.sheetBody.querySelectorAll("[data-sav-goal]").forEach((btn) => {
            btn.addEventListener("click", () => {
              sd.goal = btn.dataset.savGoal;
              openSavingsTopUpSheet();
            });
          });
          els.sheetBody.querySelectorAll("[data-sav-amt]").forEach((btn) => {
            btn.addEventListener("click", () => {
              sd.amount = Number(btn.dataset.savAmt);
              openSavingsTopUpSheet();
            });
          });
          document.getElementById("roundUpSw")?.addEventListener("click", () => {
            state.autoSaveRoundUp = !state.autoSaveRoundUp;
            showToast(state.autoSaveRoundUp ? "Auto-save round-ups turned On" : "Auto-save round-ups turned Off");
            openSavingsTopUpSheet();
          });
          document.getElementById("savConfirmBtn")?.addEventListener("click", () => {
            if (!canSave) return;
            state.balance = Math.round((state.balance - sd.amount) * 100) / 100;
            state.savingsBalance = Math.round((state.savingsBalance + sd.amount) * 100) / 100;
            state.transactions.unshift({
              id: `tx-${Date.now()}`,
              ref: generateRef("NB-SAV"),
              name: `Savings · ${sd.goal}`,
              type: "transfer",
              typeLabel: "Internal transfer",
              direction: "out",
              amount: sd.amount,
              fee: 0,
              total: sd.amount,
              status: "Successful",
              date: "Today, 09:42",
              group: "Today",
              bank: BANK_NAME,
              accountMasked: maskAccount(SAVINGS_NUMBER),
              refreshCount: 0,
            });
            closeSheet();
            showToast(`Moved ${formatMoney(sd.amount)} to ${sd.goal}`);
            render();
          });
        },
      });
    }

    function openDemoControlsSheet() {
      openSheet({
        title: "Presentation controls (Demo)",
        bodyHtml: `
          <div class="stack">
            <div class="field">
              <label class="field-label" for="sheetOutcomeSel">Next payment connection / outcome</label>
              <select class="select" id="sheetOutcomeSel">
                <option value="auto" ${state.simulatorOutcome === "auto" ? "selected" : ""}>Normal connection (automatic)</option>
                <option value="drop_before_pin" ${state.simulatorOutcome === "drop_before_pin" ? "selected" : ""}>Drop network before PIN</option>
                <option value="drop_after_pin" ${state.simulatorOutcome === "drop_after_pin" ? "selected" : ""}>Drop network after PIN (Pending)</option>
                <option value="failed_not_deducted" ${state.simulatorOutcome === "failed_not_deducted" ? "selected" : ""}>Force Failed (not deducted)</option>
                <option value="failed_deducted" ${state.simulatorOutcome === "failed_deducted" ? "selected" : ""}>Force Failed (deducted)</option>
              </select>
            </div>
            <div class="summary-card">
              <div class="summary-row"><span class="summary-label">Demo PIN</span><span class="summary-val tabular">${escapeHtml(state.user.pin)}</span></div>
              <div class="summary-row"><span class="summary-label">Recovery code</span><span class="summary-val tabular">${RECOVERY_CODE}</span></div>
              <div class="summary-row"><span class="summary-label">Valid accounts</span><span class="summary-val tabular">1000200030 · 2000300040 · 3000400050</span></div>
              <div class="summary-row"><span class="summary-label">Meter refs</span><span class="summary-val tabular">0542871934 · 0245550101 · 0207770202</span></div>
            </div>
            <div class="btn-pair">
              <button type="button" class="btn btn--secondary" id="sheetThemeBtn">${state.theme === "dark" ? "Light mode" : "Dark mode"}</button>
              <button type="button" class="btn btn--secondary" id="sheetBgBtn">Simulate background</button>
            </div>
          </div>
        `,
        footerHtml: `
          <button type="button" class="btn btn--secondary" id="sheetResetDemoBtn">Reset demo</button>
          <button type="button" class="btn btn--primary" id="sheetCloseDemoBtn">Done</button>
        `,
        onBind: () => {
          document.getElementById("sheetOutcomeSel")?.addEventListener("change", (e) => {
            state.simulatorOutcome = e.target.value;
            syncThemeAndDisplayAttrs();
          });
          document.getElementById("sheetThemeBtn")?.addEventListener("click", () => {
            state.theme = state.theme === "dark" ? "light" : "dark";
            render();
            openDemoControlsSheet();
          });
          document.getElementById("sheetBgBtn")?.addEventListener("click", () => {
            if (state.signedIn) {
              state.balanceHidden = true;
              announce("Balance hidden");
              render();
            }
            closeSheet();
            showToast("Simulated background — balance hidden");
          });
          document.getElementById("sheetResetDemoBtn")?.addEventListener("click", () => {
            clearRevealTimer();
            clearProcessingTimers();
            state = createInitialState();
            closeSheet();
            showToast("Demo account reset");
            render();
          });
          document.getElementById("sheetCloseDemoBtn")?.addEventListener("click", closeSheet);
        },
      });
    }

    function openHistoryFilterSheet() {
      state.historyFilterDraft = { ...state.historyFilter };
      renderFilterSheet();
    }

    function renderFilterSheet() {
      const d = state.historyFilterDraft;
      const types = [
        { k: "all", label: "All" },
        { k: "transfer", label: "Transfer" },
        { k: "payment", label: "Payment" },
        { k: "airtime", label: "Airtime & Data" },
        { k: "received", label: "Received" },
      ];
      const statuses = [
        { k: "all", label: "All" },
        { k: "Successful", label: "Successful" },
        { k: "Pending", label: "Pending" },
        { k: "Failed", label: "Failed" },
      ];

      openSheet({
        title: "Filter history",
        bodyHtml: `
          <div class="stack">
            <div class="field">
              <span class="field-label">Type</span>
              <div class="chip-row">
                ${types
                  .map(
                    (t) => `<button type="button" class="chip" data-filter-type="${t.k}" aria-pressed="${d.type === t.k}">${t.label}</button>`
                  )
                  .join("")}
              </div>
            </div>
            <div class="field">
              <span class="field-label">Status</span>
              <div class="chip-row">
                ${statuses
                  .map(
                    (s) => `<button type="button" class="chip" data-filter-status="${s.k}" aria-pressed="${d.status === s.k}">${s.label}</button>`
                  )
                  .join("")}
              </div>
            </div>
          </div>
        `,
        footerHtml: `
          <button type="button" class="btn btn--secondary" id="sheetClearBtn">Clear</button>
          <button type="button" class="btn btn--primary" id="sheetApplyBtn">Apply</button>
        `,
        onBind: () => {
          els.sheetBody.querySelectorAll("[data-filter-type]").forEach((btn) => {
            btn.addEventListener("click", () => {
              state.historyFilterDraft.type = btn.dataset.filterType;
              renderFilterSheet();
            });
          });
          els.sheetBody.querySelectorAll("[data-filter-status]").forEach((btn) => {
            btn.addEventListener("click", () => {
              state.historyFilterDraft.status = btn.dataset.filterStatus;
              renderFilterSheet();
            });
          });
          document.getElementById("sheetClearBtn")?.addEventListener("click", () => {
            state.historyFilterDraft = { type: "all", status: "all" };
            state.historyFilter = { type: "all", status: "all" };
            closeSheet();
            render();
          });
          document.getElementById("sheetApplyBtn")?.addEventListener("click", () => {
            state.historyFilter = { ...state.historyFilterDraft };
            closeSheet();
            render();
          });
        },
      });
    }

    /* ----------------------------------------------------------------------
       Shared UI Fragments
       ---------------------------------------------------------------------- */
    function statusChipHtml(status) {
      if (status === "Successful") {
        return `<span class="status-chip status-chip--success">${ICONS.tick}<span>Successful</span></span>`;
      }
      if (status === "Pending") {
        return `<span class="status-chip status-chip--pending">${ICONS.clock}<span>Pending</span></span>`;
      }
      return `<span class="status-chip status-chip--failed">${ICONS.cross}<span>Failed</span></span>`;
    }

    function renderKeypadHtml({ showDecimal = false } = {}) {
      const bottomLeft = showDecimal
        ? `<button type="button" class="key" data-key=".">.</button>`
        : `<span class="key key--empty" aria-hidden="true"></span>`;

      return `
        <div class="keypad" role="group" aria-label="Numeric keypad">
          ${["1", "2", "3", "4", "5", "6", "7", "8", "9"]
            .map((d) => `<button type="button" class="key tabular" data-key="${d}">${d}</button>`)
            .join("")}
          ${bottomLeft}
          <button type="button" class="key tabular" data-key="0">0</button>
          <button type="button" class="key" data-key="backspace" aria-label="Delete">${ICONS.backspace}</button>
        </div>
      `;
    }

    function bindKeypad(onInput) {
      els.screenMain.querySelectorAll("[data-key]").forEach((btn) => {
        btn.addEventListener("click", () => {
          onInput(btn.dataset.key);
        });
      });
    }

    function renderPinDotsHtml(count) {
      return `
        <div class="pin-dots" role="img" aria-label="${count} of 4 PIN digits entered">
          ${[0, 1, 2, 3]
            .map((i) => `<span class="pin-dot ${i < count ? "pin-dot--filled" : ""}"></span>`)
            .join("")}
        </div>
      `;
    }

    function renderWhyLine(text) {
      if (!text) return "";
      return `<p class="why-line">${ICONS.info}<span>${escapeHtml(text)}</span></p>`;
    }

    function renderSwitchRow({ id, title, sub, checked }) {
      return `
        <div class="switch-row">
          <div>
            <strong style="display:block; font-size:0.95em;">${escapeHtml(title)}</strong>
            ${sub ? `<span class="caption">${escapeHtml(sub)}</span>` : ""}
          </div>
          <button type="button" class="switch-btn" id="${id}" role="switch" aria-checked="${checked}">
            <span>${checked ? "On" : "Off"}</span>
            <span class="switch-track" aria-hidden="true"><span class="switch-thumb"></span></span>
          </button>
        </div>
      `;
    }

    function resetFlow(kind = "transfer") {
      state.flow = {
        kind,
        channel: "bank",
        bank: "",
        accountDigits: "",
        recipientFound: null,
        categoryId: "electricity",
        provider: null,
        optionChip: "",
        customerDigits: "",
        customerLookup: null,
        network: NETWORKS[0],
        airtimeMode: "airtime",
        selectedBundleId: DATA_BUNDLES[1].id,
        phoneDigits: "",
        amountStr: "",
        note: "",
        fee: 0,
        total: 0,
        pinInput: "",
        pinError: "",
        connectionError: "",
        processingStep: 1,
        outcome: null,
        resultTxId: null,
      };
    }

    /* ----------------------------------------------------------------------
       Header & Bottom Nav Configuration
       ---------------------------------------------------------------------- */
    const TAB_SCREENS = new Set([
      "home",
      "transfers",
      "history",
      "profile",
      "receive",
      "alerts",
      "alert-detail",
      "tx-detail",
      "receipt",
      "report-tx",
      "report-received",
      "request-status",
      "profile-info",
      "profile-settings",
      "profile-display",
      "profile-help",
    ]);

    function activeTabForScreen(screen) {
      if (screen === "transfers") return "transfers";
      if (
        screen === "history" ||
        screen === "tx-detail" ||
        screen === "receipt" ||
        screen === "report-tx" ||
        screen === "report-received"
      ) {
        return "history";
      }
      if (screen.startsWith("profile") || screen === "request-status") return "profile";
      return "home";
    }

    function getHeaderConfig(screen) {
      const first = getFirstName(state.user.fullName);
      switch (screen) {
        case "signin":
          return { title: "Sign in", subtitle: `Welcome back, ${first}` };
        case "signin-paused":
          return { title: "Sign-in paused", subtitle: "" };
        case "create-account":
          return { title: "Create account", subtitle: `Step ${state.createAcct.step} of 3` };
        case "reset-pin":
          return { title: "Reset PIN", subtitle: "Verify your identity" };
        case "receive":
          return { title: "Receive Money", subtitle: "Share details or request payment" };
        case "transfers":
          return { title: "Transfers", subtitle: "Send money securely and easily." };
        case "send-recipient":
          return { title: "Send Money", subtitle: "Who are you sending to?" };
        case "choose-bank":
          return { title: state.flow.channel === "momo" ? "Choose wallet" : "Choose bank", subtitle: "Select destination" };
        case "send-check":
          return { title: "Check recipient", subtitle: "Confirm account details" };
        case "send-amount":
          return { title: "Amount", subtitle: `To ${state.flow.recipientFound?.name || ""}` };
        case "send-review":
          return { title: "Review Transfer", subtitle: "Check the details before confirming." };
        case "bills-category":
          return { title: "Pay Bills", subtitle: "Choose a service category" };
        case "bills-provider":
          return { title: "Select service provider", subtitle: "" };
        case "bills-details":
          return { title: "Bill details", subtitle: state.flow.provider?.name || "" };
        case "bills-amount":
          return { title: "Payment amount", subtitle: state.flow.provider?.name || "" };
        case "bills-review":
          return { title: "Review Payment", subtitle: "Check the details before confirming." };
        case "airtime-details":
          return { title: "Airtime & Data", subtitle: "Top up airtime or buy bundles" };
        case "airtime-review":
          return { title: "Review Purchase", subtitle: "Check the details before confirming." };
        case "confirm-pin":
          return { title: "Confirm transaction", subtitle: "Enter your PIN to authorise it." };
        case "result":
          return { title: "Transaction status", subtitle: "" };
        case "history":
          return { title: "History", subtitle: "Your recent transactions" };
        case "tx-detail": {
          const tx = state.transactions.find((t) => t.id === state.activeTxId);
          return { title: "Transaction", subtitle: "", rightHtml: tx ? statusChipHtml(tx.status) : "" };
        }
        case "receipt": {
          const tx = state.transactions.find((t) => t.id === state.activeTxId);
          const title =
            tx?.type === "transfer"
              ? "Transfer Receipt"
              : tx?.type === "airtime"
              ? "Purchase Receipt"
              : "Payment Receipt";
          return { title, subtitle: "" };
        }
        case "alerts":
          return { title: "Alerts", subtitle: "Important account notices" };
        case "alert-detail":
          return { title: "Alert", subtitle: "" };
        case "report-tx":
          return { title: "Report a transaction", subtitle: "Tell us what happened" };
        case "report-received":
          return { title: "Report received", subtitle: "" };
        case "request-status":
          return { title: "Request status", subtitle: "" };
        case "profile":
          return { title: "Profile", subtitle: "" };
        case "profile-info":
          return { title: "Your information", subtitle: "" };
        case "profile-settings":
          return { title: "Settings", subtitle: "" };
        case "profile-display":
          return { title: "Display and text", subtitle: "" };
        case "profile-help":
          return { title: "Help centre", subtitle: "" };
        default:
          return { title: "Ember Bank", subtitle: "" };
      }
    }

    /* ----------------------------------------------------------------------
       Screen Renderers
       ---------------------------------------------------------------------- */

    function renderWelcome() {
      const animateCls = state.welcomeAnimate && !state.reduceMotion ? "welcome-logo-wrap--animate" : "";
      state.welcomeAnimate = false;

      els.screenMain.innerHTML = `
        <div class="welcome-top">
          <div class="welcome-logo-wrap ${animateCls}">
            <img src="assets/ember-bank-logo.png" alt="Ember Bank, est. 2026" class="welcome-logo-img" />
          </div>
        </div>
        <div class="welcome-body">
          <h1 class="welcome-title">Welcome</h1>
          <p class="welcome-sub">Every fee shown before you pay.</p>
          <div class="spacer"></div>
          <div class="stack-sm">
            <button type="button" class="btn btn--primary" id="welcomeSigninBtn">
              ${ICONS.lock}
              <span>Sign in</span>
            </button>
            <button type="button" class="btn btn--secondary" id="welcomeCreateBtn">
              Create account
            </button>
            <p class="caption" style="text-align:center; margin-top:4px;">
              Demo banking account · PIN 1234
            </p>
          </div>
        </div>
      `;

      document.getElementById("welcomeSigninBtn")?.addEventListener("click", () => {
        state.signinPin = "";
        state.signinError = "";
        go("signin");
      });
      document.getElementById("welcomeCreateBtn")?.addEventListener("click", () => {
        state.createAcct = {
          step: 1,
          fullName: "",
          mobile: "",
          region: "Greater Accra",
          consent: false,
          pin1: "",
          pin2: "",
          phase: "first",
          error: "",
        };
        go("create-account");
      });
    }

    function renderSignin() {
      const canSubmit = state.signinPin.length === 4;
      els.screenMain.innerHTML = `
        <div class="stack-fill">
          ${
            state.signinError
              ? `<div class="notice notice--error" role="alert">${ICONS.warn}<span>${escapeHtml(state.signinError)}</span></div>`
              : ""
          }
          <div class="solid-card solid-card--pad stack-sm" style="text-align:center;">
            <span class="caption">Enter your 4-digit PIN</span>
            ${renderPinDotsHtml(state.signinPin.length)}
          </div>

          ${renderKeypadHtml()}

          <div class="stack-sm">
            <button type="button" class="btn btn--primary" id="signinSubmitBtn" ${canSubmit ? "" : "disabled"}>
              Sign in
            </button>
            ${!canSubmit ? renderWhyLine("Enter all 4 PIN digits to sign in.") : ""}
            <button type="button" class="btn btn--secondary" id="signinBioBtn">
              ${ICONS.fingerprint}
              <span>Use fingerprint</span>
            </button>
            <button type="button" class="btn btn--text" id="signinForgotBtn">
              Forgot PIN?
            </button>
          </div>
        </div>
      `;

      bindKeypad((k) => {
        state.signinError = "";
        if (k === "backspace") state.signinPin = state.signinPin.slice(0, -1);
        else if (state.signinPin.length < 4 && /^\d$/.test(k)) state.signinPin += k;
        renderSignin();
      });

      document.getElementById("signinSubmitBtn")?.addEventListener("click", handleSigninAttempt);
      document.getElementById("signinBioBtn")?.addEventListener("click", completeSignIn);
      document.getElementById("signinForgotBtn")?.addEventListener("click", () => {
        state.resetPin = {
          step: 1,
          mobile: state.user.mobile,
          code: "",
          pin1: "",
          pin2: "",
          phase: "first",
          error: "",
        };
        go("reset-pin");
      });
    }

    function handleSigninAttempt() {
      if (state.signinPin !== state.user.pin) {
        state.signinAttemptsLeft -= 1;
        state.signinPin = "";
        if (state.signinAttemptsLeft <= 0) {
          state.signinError = "";
          go("signin-paused", { push: false });
          return;
        }
        const word = state.signinAttemptsLeft === 1 ? "1 try left" : `${state.signinAttemptsLeft} tries left`;
        state.signinError = `That PIN is not right. ${word}. Try again or reset your PIN.`;
        renderSignin();
        return;
      }
      completeSignIn();
    }

    function completeSignIn() {
      state.signedIn = true;
      state.signinPin = "";
      state.signinAttemptsLeft = 3;
      state.signinError = "";
      state.balanceHidden = state.hideBalanceOnSignin;
      state.historyStack = [];
      go("home", { push: false });
    }

    function renderSigninPaused() {
      els.screenMain.innerHTML = `
        <div class="stack-fill">
          <div class="notice notice--error" role="alert">
            ${ICONS.lock}
            <span>Too many wrong PIN entries. Sign-in is paused to protect your account.</span>
          </div>
          <div class="solid-card solid-card--pad stack-sm">
            <h2 class="section-title">Reset your PIN to continue</h2>
            <p class="caption">Use your mobile number and recovery code (${RECOVERY_CODE}) to set a new PIN.</p>
          </div>
          <div class="spacer"></div>
          <button type="button" class="btn btn--primary" id="pausedResetBtn">Reset my PIN</button>
        </div>
      `;
      document.getElementById("pausedResetBtn")?.addEventListener("click", () => {
        state.resetPin = {
          step: 1,
          mobile: state.user.mobile,
          code: "",
          pin1: "",
          pin2: "",
          phase: "first",
          error: "",
        };
        go("reset-pin");
      });
    }

    function renderCreateAccount() {
      const c = state.createAcct;
      if (c.step === 1) {
        const nameOk = c.fullName.trim().length >= 2;
        const phoneDigits = c.mobile.replace(/\D/g, "");
        const phoneOk = phoneDigits.length === 10 && phoneDigits.startsWith("0");
        const canNext = nameOk && phoneOk;
        const why = !nameOk
          ? "Enter your full name to continue."
          : !phoneOk
          ? "Enter a 10-digit mobile number starting with 0."
          : "";

        els.screenMain.innerHTML = `
          <div class="stack-fill">
            <div class="solid-card solid-card--pad stack">
              <div class="field">
                <label class="field-label" for="caFullName">Full name</label>
                <input class="input" id="caFullName" type="text" value="${escapeHtml(c.fullName)}" placeholder="e.g., Shadrach Osei" />
                <span class="field-hint">This name appears on your home greeting, profile, card and receipts.</span>
              </div>
              <div class="field">
                <label class="field-label" for="caMobile">Mobile number</label>
                <input class="input tabular" id="caMobile" type="tel" value="${escapeHtml(c.mobile)}" placeholder="0245550101" />
                <span class="field-hint">Used for alerts and PIN recovery (10 digits starting with 0).</span>
              </div>
            </div>
            <div class="spacer"></div>
            <div>
              <button type="button" class="btn btn--primary" id="caStep1Btn" ${canNext ? "" : "disabled"}>Continue</button>
              ${why ? renderWhyLine(why) : ""}
            </div>
          </div>
        `;

        function syncStep1() {
          const nOk = c.fullName.trim().length >= 2;
          const p = c.mobile.replace(/\D/g, "");
          const pOk = p.length === 10 && p.startsWith("0");
          const btn = document.getElementById("caStep1Btn");
          if (btn) btn.disabled = !(nOk && pOk);
          const whyEl = els.screenMain.querySelector(".why-line span");
          if (whyEl) {
            whyEl.textContent = !nOk
              ? "Enter your full name to continue."
              : !pOk
              ? "Enter a 10-digit mobile number starting with 0."
              : "";
            whyEl.parentElement.hidden = nOk && pOk;
          }
        }

        document.getElementById("caFullName")?.addEventListener("input", (e) => {
          c.fullName = e.target.value;
          syncStep1();
        });
        document.getElementById("caMobile")?.addEventListener("input", (e) => {
          c.mobile = e.target.value;
          syncStep1();
        });
        document.getElementById("caStep1Btn")?.addEventListener("click", () => {
          c.step = 2;
          render();
        });
      } else if (c.step === 2) {
        els.screenMain.innerHTML = `
          <div class="stack-fill">
            <div class="solid-card solid-card--pad stack">
              <div class="field">
                <label class="field-label" for="caRegion">Region</label>
                <select class="select" id="caRegion">
                  ${REGIONS.map((r) => `<option value="${r}" ${c.region === r ? "selected" : ""}>${r}</option>`).join("")}
                </select>
                <span class="field-hint">Used to tailor local utility providers.</span>
              </div>
              <label class="check-row">
                <input type="checkbox" id="caConsent" ${c.consent ? "checked" : ""} />
                <span>
                  <strong style="display:block;">I agree to open a demo account</strong>
                  <span class="field-hint">No real banking funds or personal credentials are stored.</span>
                </span>
              </label>
            </div>
            <div class="spacer"></div>
            <div>
              <button type="button" class="btn btn--primary" id="caStep2Btn" ${c.consent ? "" : "disabled"}>Continue</button>
              ${!c.consent ? renderWhyLine("Tick the confirmation box to continue.") : ""}
            </div>
          </div>
        `;
        document.getElementById("caRegion")?.addEventListener("change", (e) => {
          c.region = e.target.value;
        });
        document.getElementById("caConsent")?.addEventListener("change", (e) => {
          c.consent = e.target.checked;
          renderCreateAccount();
        });
        document.getElementById("caStep2Btn")?.addEventListener("click", () => {
          c.step = 3;
          c.pin1 = "";
          c.pin2 = "";
          c.phase = "first";
          c.error = "";
          render();
        });
      } else {
        const activePin = c.phase === "first" ? c.pin1 : c.pin2;
        els.screenMain.innerHTML = `
          <div class="stack-fill">
            ${c.error ? `<div class="notice notice--error" role="alert">${ICONS.warn}<span>${escapeHtml(c.error)}</span></div>` : ""}
            <div class="solid-card solid-card--pad stack-sm" style="text-align:center;">
              <strong>${c.phase === "first" ? "Choose a 4-digit PIN" : "Re-enter your 4-digit PIN"}</strong>
              <span class="field-hint">Used to sign in and authorise payments.</span>
              ${renderPinDotsHtml(activePin.length)}
            </div>
            ${renderKeypadHtml()}
            <div>
              <button type="button" class="btn btn--primary" id="caPinNextBtn" ${activePin.length === 4 ? "" : "disabled"}>
                ${c.phase === "first" ? "Continue" : "Finish and sign in"}
              </button>
              ${activePin.length < 4 ? renderWhyLine("Enter all 4 digits to continue.") : ""}
            </div>
          </div>
        `;

        bindKeypad((k) => {
          c.error = "";
          const prop = c.phase === "first" ? "pin1" : "pin2";
          if (k === "backspace") c[prop] = c[prop].slice(0, -1);
          else if (c[prop].length < 4 && /^\d$/.test(k)) c[prop] += k;
          renderCreateAccount();
        });

        document.getElementById("caPinNextBtn")?.addEventListener("click", () => {
          if (c.phase === "first") {
            c.phase = "confirm";
            renderCreateAccount();
            return;
          }
          if (c.pin1 !== c.pin2) {
            c.pin1 = "";
            c.pin2 = "";
            c.phase = "first";
            c.error = "The two PINs did not match. Choose your PIN again.";
            renderCreateAccount();
            return;
          }
          const cleanName = c.fullName.trim();
          const slug = cleanName.toLowerCase().replace(/[^a-z0-9]+/g, ".");
          state.user.fullName = cleanName;
          state.user.mobile = c.mobile.replace(/\D/g, "");
          state.user.email = `${slug || "customer"}@emberbank.demo`;
          state.user.region = c.region;
          state.user.pin = c.pin1;
          completeSignIn();
          showToast(`Account created. Welcome, ${getFirstName(cleanName)}`);
        });
      }
    }

    function renderResetPin() {
      const r = state.resetPin;
      if (r.step === 1) {
        const digits = r.mobile.replace(/\D/g, "");
        const valid = digits.length === 10 && digits.startsWith("0");
        els.screenMain.innerHTML = `
          <div class="stack-fill">
            <div class="solid-card solid-card--pad stack">
              <div class="field">
                <label class="field-label" for="rpMobile">Mobile number</label>
                <input class="input tabular" id="rpMobile" type="tel" value="${escapeHtml(r.mobile)}" placeholder="0245550101" />
                <span class="field-hint">Enter the 10-digit mobile number on your account.</span>
              </div>
            </div>
            <div class="spacer"></div>
            <div>
              <button type="button" class="btn btn--primary" id="rpStep1Btn" ${valid ? "" : "disabled"}>Send recovery code</button>
              ${!valid ? renderWhyLine("Enter a 10-digit mobile number starting with 0.") : ""}
            </div>
          </div>
        `;
        document.getElementById("rpMobile")?.addEventListener("input", (e) => {
          r.mobile = e.target.value;
          const d = r.mobile.replace(/\D/g, "");
          const btn = document.getElementById("rpStep1Btn");
          if (btn) btn.disabled = !(d.length === 10 && d.startsWith("0"));
        });
        document.getElementById("rpStep1Btn")?.addEventListener("click", () => {
          r.step = 2;
          r.code = "";
          r.error = "";
          renderResetPin();
        });
      } else if (r.step === 2) {
        const valid = r.code.trim().length === 6;
        els.screenMain.innerHTML = `
          <div class="stack-fill">
            ${r.error ? `<div class="notice notice--error" role="alert">${ICONS.warn}<span>${escapeHtml(r.error)}</span></div>` : ""}
            <div class="solid-card solid-card--pad stack">
              <div class="field">
                <label class="field-label" for="rpCode">Recovery code</label>
                <input class="input tabular" id="rpCode" type="text" inputmode="numeric" maxlength="6" value="${escapeHtml(r.code)}" placeholder="482913" />
                <span class="field-hint">Demo recovery code: ${RECOVERY_CODE}</span>
              </div>
            </div>
            <div class="spacer"></div>
            <div>
              <button type="button" class="btn btn--primary" id="rpStep2Btn" ${valid ? "" : "disabled"}>Verify code</button>
              ${!valid ? renderWhyLine("Enter the 6-digit recovery code.") : ""}
            </div>
          </div>
        `;
        document.getElementById("rpCode")?.addEventListener("input", (e) => {
          r.code = e.target.value.replace(/\D/g, "").slice(0, 6);
          r.error = "";
          const btn = document.getElementById("rpStep2Btn");
          if (btn) btn.disabled = r.code.length !== 6;
        });
        document.getElementById("rpStep2Btn")?.addEventListener("click", () => {
          if (r.code !== RECOVERY_CODE) {
            r.error = "That code is not right. Try again.";
            renderResetPin();
            return;
          }
          r.step = 3;
          r.pin1 = "";
          r.pin2 = "";
          r.phase = "first";
          r.error = "";
          renderResetPin();
        });
      } else {
        const active = r.phase === "first" ? r.pin1 : r.pin2;
        els.screenMain.innerHTML = `
          <div class="stack-fill">
            ${r.error ? `<div class="notice notice--error" role="alert">${ICONS.warn}<span>${escapeHtml(r.error)}</span></div>` : ""}
            <div class="solid-card solid-card--pad stack-sm" style="text-align:center;">
              <strong>${r.phase === "first" ? "Enter a new 4-digit PIN" : "Re-enter your new PIN"}</strong>
              ${renderPinDotsHtml(active.length)}
            </div>
            ${renderKeypadHtml()}
            <button type="button" class="btn btn--primary" id="rpStep3Btn" ${active.length === 4 ? "" : "disabled"}>
              ${r.phase === "first" ? "Continue" : "Save new PIN"}
            </button>
          </div>
        `;
        bindKeypad((k) => {
          r.error = "";
          const prop = r.phase === "first" ? "pin1" : "pin2";
          if (k === "backspace") r[prop] = r[prop].slice(0, -1);
          else if (r[prop].length < 4 && /^\d$/.test(k)) r[prop] += k;
          renderResetPin();
        });
        document.getElementById("rpStep3Btn")?.addEventListener("click", () => {
          if (r.phase === "first") {
            r.phase = "confirm";
            renderResetPin();
            return;
          }
          if (r.pin1 !== r.pin2) {
            r.pin1 = "";
            r.pin2 = "";
            r.phase = "first";
            r.error = "The two PINs did not match. Choose your PIN again.";
            renderResetPin();
            return;
          }
          state.user.pin = r.pin1;
          state.signinAttemptsLeft = 3;
          state.signinPin = "";
          state.signinError = "";
          showToast("PIN updated. Sign in with your new PIN.");
          go("signin", { push: false });
        });
      }
    }

    function renderHome() {
      const first = getFirstName(state.user.fullName);
      const unreadCount = state.alerts.filter((a) => a.unread && !a.resolved).length;
      const activeAlerts = state.alerts.filter((a) => !a.resolved);
      const recentFour = state.transactions.slice(0, 4);
      const isSavings = state.activeAccountTab === "savings";
      const shownAcctName = isSavings ? SAVINGS_NAME : state.user.accountName;
      const shownAcctNum = isSavings ? SAVINGS_NUMBER : state.user.accountNumber;
      const shownBalance = isSavings ? state.savingsBalance : state.balance;

      els.screenMain.innerHTML = `
        <div class="stack">
          <div class="home-top">
            <h1 class="home-greeting">Hello, ${escapeHtml(first)}</h1>
            <div class="home-top-actions">
              <button
                type="button"
                class="header-icon-btn"
                id="homeAlertsBtn"
                aria-label="Alerts, ${unreadCount} unread"
              >
                ${ICONS.bell}
                ${unreadCount > 0 ? `<span class="unread-badge tabular">${unreadCount}</span>` : ""}
              </button>
              <button
                type="button"
                class="header-icon-btn"
                id="homeHelpBtn"
                aria-label="Help centre"
              >
                ${ICONS.headset}
              </button>
            </div>
          </div>

          <!-- Glass Hero Balance Card with Inline Account Switcher -->
          <section class="hero-card" aria-label="Account balance">
            <div class="hero-acct-tabs" role="tablist" aria-label="Switch account">
              <button type="button" class="hero-acct-tab" role="tab" data-acct-tab="everyday" aria-selected="${!isSavings}">
                Everyday
              </button>
              <button type="button" class="hero-acct-tab" role="tab" data-acct-tab="savings" aria-selected="${isSavings}">
                Savings · 14.5%
              </button>
            </div>

            <div class="hero-top">
              <div>
                <p class="hero-label">${escapeHtml(shownAcctName)}</p>
                <p class="hero-acct-num tabular">${escapeHtml(maskAccount(shownAcctNum))}</p>
              </div>
              <button
                type="button"
                class="glass-icon-btn"
                id="homeCopyAcctBtn"
                aria-label="${isSavings ? "Add to savings vault" : "Copy account number"}"
              >
                ${isSavings ? ICONS.plus : ICONS.copy}
              </button>
            </div>
            <div class="hero-divider"></div>
            <div class="hero-bottom">
              <div>
                <p class="hero-label">${isSavings ? "Vault Balance · 14.5% p.a." : "Available Balance"}</p>
                ${
                  state.balanceHidden
                    ? `<p class="money-large tabular" aria-label="Balance hidden">••••••</p>`
                    : formatMoneyPartsHtml(shownBalance)
                }
              </div>
              <button
                type="button"
                class="glass-icon-btn"
                id="homeToggleBalanceBtn"
                aria-label="${state.balanceHidden ? "Show balance" : "Hide balance"}"
                aria-pressed="${state.balanceHidden}"
              >
                ${state.balanceHidden ? ICONS.eyeOff : ICONS.eye}
              </button>
            </div>
          </section>

          <!-- 2 x 2 Glass Quick Action Tiles -->
          <section class="quick-grid" aria-label="Quick actions">
            <button type="button" class="quick-tile" id="qaSendBtn">
              <span class="tile-chip tile-chip--solid">${ICONS.send}</span>
              <span>Send Money</span>
            </button>
            <button type="button" class="quick-tile" id="qaReceiveBtn">
              <span class="tile-chip">${ICONS.receive}</span>
              <span>Receive Money</span>
            </button>
            <button type="button" class="quick-tile" id="qaBillsBtn">
              <span class="tile-chip">${ICONS.bills}</span>
              <span>Pay Bills</span>
            </button>
            <button type="button" class="quick-tile" id="qaAirtimeBtn">
              <span class="tile-chip">${ICONS.airtime}</span>
              <span>Airtime & Data</span>
            </button>
          </section>

          <!-- Glass Alert Panel (only when alerts exist) -->
          ${
            activeAlerts.length > 0 && state.alertsEnabled
              ? `<section class="glass-panel" aria-label="Alerts">
                  ${activeAlerts
                    .map((a) => {
                      if (a.kind === "unfamiliar") {
                        return `
                          <div class="alert-row">
                            <span class="alert-icon alert-icon--danger">${ICONS.warn}</span>
                            <div class="alert-copy">
                              <p class="alert-title">${escapeHtml(a.title).replace(/GH₵\s([\d,.]+)/g, '<span style="white-space:nowrap;">GH₵ $1</span>')}</p>
                              <p class="alert-sub">${escapeHtml(a.subtitle)}</p>
                            </div>
                            <button type="button" class="btn btn--primary btn--small" data-open-alert="${a.id}">
                              Review
                            </button>
                          </div>
                        `;
                      }
                      return `
                        <button type="button" class="alert-row" data-open-alert="${a.id}">
                          <span class="alert-icon alert-icon--pending">${ICONS.clock}</span>
                          <div class="alert-copy">
                            <p class="alert-title">${escapeHtml(a.title)}</p>
                            <p class="alert-sub">${escapeHtml(a.subtitle)}</p>
                          </div>
                          ${ICONS.chevron}
                        </button>
                      `;
                    })
                    .join("")}
                </section>`
              : ""
          }

          <!-- Compact Virtual Debit Card Strip (opens Glass Card Sheet) -->
          <button type="button" class="card-strip" id="homeCardStripBtn">
            <span class="mini-card-art ${state.card.frozen ? "mini-card-art--frozen" : ""}" aria-hidden="true">
              <span>EMBER</span>
              <span class="tabular">4756</span>
            </span>
            <div class="detail-main">
              <p class="detail-name">Ember Virtual Card</p>
              <p class="detail-sub">${state.card.frozen ? "Frozen · Tap to unfreeze" : `Active · Limit ${formatMoney(state.card.dailyLimit)}/day`}</p>
            </div>
            <span class="status-chip ${state.card.frozen ? "status-chip--failed" : "status-chip--success"}">
              ${state.card.frozen ? ICONS.lock : ICONS.tick}
              <span>${state.card.frozen ? "Frozen" : "Active"}</span>
            </span>
          </button>

          <!-- Ember Bank Offers Strip (opens interactive Glass Sheets, no extra screens) -->
          <section class="stack-sm" aria-labelledby="homeOffersHeading">
            <h2 class="section-title" id="homeOffersHeading">Ember Bank offers</h2>
            <div class="offers-scroll">
              <button type="button" class="offer-card" id="offerLoanBtn">
                <span class="offer-badge">Pre-approved</span>
                <p class="offer-title">Ember Flex Loan</p>
                <p class="offer-sub">Up to GH₵ 2,500 · 1.8%/mo · instant decision</p>
              </button>
              <button type="button" class="offer-card" id="offerSavingsBtn">
                <span class="offer-badge">14.5% p.a.</span>
                <p class="offer-title">Goal Savings Vault</p>
                <p class="offer-sub">Save for tuition or a laptop with daily interest</p>
              </button>
              <button type="button" class="offer-card" id="offerRoundUpBtn">
                <span class="offer-badge">${state.autoSaveRoundUp ? "Active" : "Smart save"}</span>
                <p class="offer-title">Auto-Save Round-Ups</p>
                <p class="offer-sub">Move GH₵ 2 spare change on every payment</p>
              </button>
            </div>
          </section>

          <!-- Recent Transactions -->
          <section class="stack-sm" aria-labelledby="homeRecentHeading">
            <div class="row-between">
              <h2 class="section-title" id="homeRecentHeading">Recent transactions</h2>
              <button type="button" class="link-btn" id="homeViewAllBtn">View all</button>
            </div>
            <div class="solid-card">
              ${recentFour
                .map((tx) => {
                  const statusCls =
                    tx.status === "Successful"
                      ? "amt--success"
                      : tx.status === "Pending"
                      ? "amt--pending"
                      : "amt--failed";
                  const statusIcon =
                    tx.status === "Successful"
                      ? ICONS.tick
                      : tx.status === "Pending"
                      ? ICONS.clock
                      : ICONS.cross;
                  return `
                    <button type="button" class="compact-row" data-open-tx="${tx.id}">
                      <span class="compact-name">${escapeHtml(tx.name)}</span>
                      <span class="compact-amt tabular ${statusCls}" aria-label="${escapeHtml(tx.status)} ${escapeHtml(formatSignedMoney(tx.amount, tx.direction))}">
                        ${statusIcon}
                        <span>${escapeHtml(formatSignedMoney(tx.amount, tx.direction))}</span>
                      </span>
                    </button>
                  `;
                })
                .join("")}
            </div>
          </section>
        </div>
      `;

      els.screenMain.querySelectorAll("[data-acct-tab]").forEach((btn) => {
        btn.addEventListener("click", () => {
          state.activeAccountTab = btn.dataset.acctTab;
          renderHome();
        });
      });

      document.getElementById("homeAlertsBtn")?.addEventListener("click", () => {
        state.alerts.forEach((a) => (a.unread = false));
        go("alerts");
      });
      document.getElementById("homeHelpBtn")?.addEventListener("click", () => go("profile-help"));
      document.getElementById("homeCopyAcctBtn")?.addEventListener("click", () => {
        if (isSavings) {
          openSavingsTopUpSheet();
          return;
        }
        if (navigator.clipboard?.writeText) navigator.clipboard.writeText(state.user.accountNumber).catch(() => {});
        showToast("Account number copied");
      });
      document.getElementById("homeToggleBalanceBtn")?.addEventListener("click", () => {
        state.balanceHidden = !state.balanceHidden;
        announce(state.balanceHidden ? "Balance hidden" : "Balance shown");
        renderHome();
        document.getElementById("homeToggleBalanceBtn")?.focus();
      });

      document.getElementById("qaSendBtn")?.addEventListener("click", () => {
        resetFlow("transfer");
        go("send-recipient");
      });
      document.getElementById("qaReceiveBtn")?.addEventListener("click", () => {
        state.receiveMode = "details";
        go("receive");
      });
      document.getElementById("qaBillsBtn")?.addEventListener("click", () => {
        resetFlow("bill");
        go("bills-category");
      });
      document.getElementById("qaAirtimeBtn")?.addEventListener("click", () => {
        resetFlow("airtime");
        go("airtime-details");
      });

      document.getElementById("homeCardStripBtn")?.addEventListener("click", openCardControlsSheet);
      document.getElementById("offerLoanBtn")?.addEventListener("click", openLoanOfferSheet);
      document.getElementById("offerSavingsBtn")?.addEventListener("click", openSavingsTopUpSheet);
      document.getElementById("offerRoundUpBtn")?.addEventListener("click", openSavingsTopUpSheet);
      document.getElementById("homeViewAllBtn")?.addEventListener("click", () => go("history"));

      els.screenMain.querySelectorAll("[data-open-alert]").forEach((btn) => {
        btn.addEventListener("click", () => {
          const alert = state.alerts.find((a) => a.id === btn.dataset.openAlert);
          if (!alert) return;
          alert.unread = false;
          if (alert.kind === "pending") {
            state.activeTxId = alert.txId;
            go("tx-detail");
          } else {
            state.activeAlertId = alert.id;
            go("alert-detail");
          }
        });
      });

      els.screenMain.querySelectorAll("[data-open-tx]").forEach((btn) => {
        btn.addEventListener("click", () => {
          state.activeTxId = btn.dataset.openTx;
          go("tx-detail");
        });
      });
    }

    function renderReceive() {
      const isReq = state.receiveMode === "request";
      const shownNum = state.receiveRevealed
        ? state.user.accountNumber
        : maskAccount(state.user.accountNumber);

      // Deterministic 7x7 stylized QR pattern
      const qrPattern = [
        1,1,1,0,1,1,1,
        1,0,1,1,1,0,1,
        1,1,1,0,1,1,1,
        0,1,0,1,0,1,0,
        1,1,0,1,1,0,1,
        1,0,1,0,1,1,0,
        1,1,1,0,1,0,1,
      ];

      els.screenMain.innerHTML = `
        <div class="stack">
          <div class="seg-tabs" role="tablist" aria-label="Receive mode">
            <button type="button" class="seg-tab" role="tab" data-rcv-mode="details" aria-selected="${!isReq}">Account details</button>
            <button type="button" class="seg-tab" role="tab" data-rcv-mode="request" aria-selected="${isReq}">Request money</button>
          </div>

          ${
            !isReq
              ? `
              <p class="caption">Share these details so someone can send you money.</p>
              <div class="summary-card">
                <div class="summary-row"><span class="summary-label">Account name</span><span class="summary-val">${escapeHtml(state.user.fullName)}</span></div>
                <div class="summary-row"><span class="summary-label">Bank</span><span class="summary-val">${BANK_NAME}</span></div>
                <div class="summary-row"><span class="summary-label">Account number</span><span class="summary-val tabular">${escapeHtml(shownNum)}</span></div>
              </div>

              <button type="button" class="btn btn--secondary" id="receiveRevealBtn">
                ${state.receiveRevealed ? ICONS.eyeOff : ICONS.eye}
                <span>${state.receiveRevealed ? "Hide account number" : "Reveal account number"}</span>
              </button>

              <div class="btn-pair">
                <button type="button" class="btn btn--primary" id="receiveCopyBtn">${ICONS.copy}<span>Copy</span></button>
                <button type="button" class="btn btn--secondary" id="receiveShareBtn">${ICONS.share}<span>Share details</span></button>
              </div>
              `
              : `
              <div class="solid-card solid-card--pad stack">
                <div class="field">
                  <label class="field-label" for="reqAmtInput">Amount to request (GH₵)</label>
                  <input class="input tabular" id="reqAmtInput" type="text" inputmode="decimal" value="${escapeHtml(state.requestAmount)}" placeholder="e.g., 150.00" />
                </div>
                <div class="field">
                  <label class="field-label" for="reqNoteInput">Reference / reason (optional)</label>
                  <input class="input" id="reqNoteInput" type="text" value="${escapeHtml(state.requestNote)}" placeholder="e.g., Group project printing" />
                </div>
              </div>

              <div class="qr-card">
                <div class="qr-grid" aria-label="Ember Pay QR code">
                  ${qrPattern.map((bit) => `<span class="qr-cell ${bit ? "qr-cell--on" : ""}"></span>`).join("")}
                </div>
                <strong class="tabular">${state.requestAmount ? escapeHtml(formatMoney(state.requestAmount)) : "Open amount"} · ${escapeHtml(state.user.fullName)}</strong>
                <span class="caption">Scan with Ember Bank or share payment link</span>
                <button type="button" class="btn btn--primary" id="reqShareBtn">${ICONS.share}<span>Share payment link</span></button>
              </div>
              `
          }
        </div>
      `;

      els.screenMain.querySelectorAll("[data-rcv-mode]").forEach((btn) => {
        btn.addEventListener("click", () => {
          state.receiveMode = btn.dataset.rcvMode;
          renderReceive();
        });
      });

      document.getElementById("receiveRevealBtn")?.addEventListener("click", () => {
        if (state.receiveRevealed) {
          clearRevealTimer();
          renderReceive();
          return;
        }
        clearRevealTimer();
        state.receiveRevealed = true;
        renderReceive();
        revealTimer = setTimeout(() => {
          state.receiveRevealed = false;
          if (state.screen === "receive") renderReceive();
        }, 8000);
      });

      document.getElementById("receiveCopyBtn")?.addEventListener("click", () => {
        if (navigator.clipboard?.writeText) navigator.clipboard.writeText(state.user.accountNumber).catch(() => {});
        showToast("Account number copied");
      });

      document.getElementById("receiveShareBtn")?.addEventListener("click", () => {
        showToast("Account details ready to share");
      });

      document.getElementById("reqAmtInput")?.addEventListener("input", (e) => {
        state.requestAmount = e.target.value.replace(/[^\d.]/g, "");
      });
      document.getElementById("reqNoteInput")?.addEventListener("input", (e) => {
        state.requestNote = e.target.value;
      });
      document.getElementById("reqShareBtn")?.addEventListener("click", () => {
        showToast("Payment request link copied");
      });
    }

    function renderTransfers() {
      const q = state.transferSearch.trim().toLowerCase();
      const filteredSaved = state.savedRecipients.filter(
        (r) =>
          !q ||
          r.name.toLowerCase().includes(q) ||
          r.bank.toLowerCase().includes(q) ||
          r.accountNumber.includes(q)
      );
      const recentTransfers = state.transactions.filter(
        (tx) =>
          tx.type === "transfer" &&
          (!q || tx.name.toLowerCase().includes(q) || (tx.bank && tx.bank.toLowerCase().includes(q)))
      );

      els.screenMain.innerHTML = `
        <div class="stack">
          <div class="solid-card solid-card--pad row-between">
            <div>
              <span class="caption">Available to send</span>
              <strong class="tabular" style="display:block; font-size:1.1em;">
                ${state.balanceHidden ? "••••••" : escapeHtml(formatMoney(state.balance))}
              </strong>
            </div>
            <span class="status-chip status-chip--brand">${ICONS.tick}<span>Protected</span></span>
          </div>

          <div class="btn-pair">
            <button type="button" class="btn btn--primary" id="trNewBankBtn">${ICONS.send}<span>To Bank</span></button>
            <button type="button" class="btn btn--secondary" id="trNewMomoBtn">${ICONS.airtime}<span>To MoMo</span></button>
          </div>

          <div class="field">
            <label class="sr-only" for="trSearchInput">Search name, bank or number</label>
            <input
              class="input"
              id="trSearchInput"
              type="search"
              value="${escapeHtml(state.transferSearch)}"
              placeholder="Search name, bank or number"
            />
          </div>

          <section class="stack-sm">
            <h2 class="section-title">Saved recipients</h2>
            <div class="solid-card">
              ${
                filteredSaved.length
                  ? filteredSaved
                      .map(
                        (r) => `
                      <button type="button" class="detail-row" data-saved-acct="${r.accountNumber}">
                        <span class="avatar-circle">${escapeHtml(initialsOf(r.name))}</span>
                        <div class="detail-main">
                          <p class="detail-name">${escapeHtml(r.name)}</p>
                          <p class="detail-sub">${escapeHtml(r.bank)} · ${escapeHtml(maskAccount(r.accountNumber))}</p>
                        </div>
                        <span class="status-chip status-chip--success">${ICONS.tick}<span>Verified</span></span>
                      </button>
                    `
                      )
                      .join("")
                  : `<div style="padding:14px;" class="caption">No saved recipients match your search.</div>`
              }
            </div>
          </section>

          <section class="stack-sm">
            <h2 class="section-title">Recent transfers</h2>
            <div class="solid-card">
              ${
                recentTransfers.length
                  ? recentTransfers
                      .slice(0, 3)
                      .map(
                        (tx) => `
                      <div class="detail-row">
                        <span class="avatar-circle">${escapeHtml(initialsOf(tx.name))}</span>
                        <div class="detail-main">
                          <p class="detail-name">${escapeHtml(tx.name)}</p>
                          <p class="detail-sub tabular">${escapeHtml(formatMoney(tx.amount))} · ${escapeHtml(tx.date)}</p>
                        </div>
                        <button type="button" class="btn btn--secondary btn--small" data-repeat-tx="${tx.id}">
                          Repeat
                        </button>
                      </div>
                    `
                      )
                      .join("")
                  : `<div style="padding:14px;" class="caption">No recent transfers match your search.</div>`
              }
            </div>
          </section>

          <section class="stack-sm">
            <h2 class="section-title">More ways to pay</h2>
            <div class="quick-grid">
              <button type="button" class="quick-tile" id="trReceiveBtn">
                <span class="tile-chip">${ICONS.receive}</span>
                <span>Receive Money</span>
              </button>
              <button type="button" class="quick-tile" id="trBillsBtn">
                <span class="tile-chip">${ICONS.bills}</span>
                <span>Pay Bills</span>
              </button>
            </div>
          </section>
        </div>
      `;

      document.getElementById("trNewBankBtn")?.addEventListener("click", () => {
        resetFlow("transfer");
        state.flow.channel = "bank";
        go("send-recipient");
      });

      document.getElementById("trNewMomoBtn")?.addEventListener("click", () => {
        resetFlow("transfer");
        state.flow.channel = "momo";
        state.flow.bank = MOMO_WALLETS[0];
        go("send-recipient");
      });

      document.getElementById("trSearchInput")?.addEventListener("input", (e) => {
        state.transferSearch = e.target.value;
        const pos = e.target.selectionStart;
        renderTransfers();
        const inp = document.getElementById("trSearchInput");
        if (inp) {
          inp.focus();
          if (typeof pos === "number") inp.setSelectionRange(pos, pos);
        }
      });

      els.screenMain.querySelectorAll("[data-saved-acct]").forEach((btn) => {
        btn.addEventListener("click", () => {
          const rec = state.savedRecipients.find((r) => r.accountNumber === btn.dataset.savedAcct);
          if (!rec) return;
          resetFlow("transfer");
          state.flow.bank = rec.bank;
          state.flow.accountDigits = rec.accountNumber;
          state.flow.recipientFound = { found: true, name: rec.name, bank: rec.bank, accountNumber: rec.accountNumber };
          go("send-amount");
        });
      });

      els.screenMain.querySelectorAll("[data-repeat-tx]").forEach((btn) => {
        btn.addEventListener("click", () => {
          const tx = state.transactions.find((t) => t.id === btn.dataset.repeatTx);
          if (!tx) return;
          resetFlow("transfer");
          state.flow.bank = tx.bank || FICTIONAL_BANKS[0];
          state.flow.accountDigits = tx.accountNumber || "1000200030";
          state.flow.recipientFound = {
            found: true,
            name: tx.name,
            bank: state.flow.bank,
            accountNumber: state.flow.accountDigits,
          };
          state.flow.amountStr = String(tx.amount);
          go("send-amount");
        });
      });

      document.getElementById("trReceiveBtn")?.addEventListener("click", () => {
        state.receiveMode = "details";
        go("receive");
      });
      document.getElementById("trBillsBtn")?.addEventListener("click", () => {
        resetFlow("bill");
        go("bills-category");
      });
    }

    /* ----------------------------------------------------------------------
       Send Money Flow (Bank Account + Mobile Money in one clean flow)
       ---------------------------------------------------------------------- */
    function renderSendRecipient() {
      const f = state.flow;
      const isMomo = f.channel === "momo";
      const numOk = isMomo
        ? f.accountDigits.length === 10 && f.accountDigits.startsWith("0")
        : f.accountDigits.length === 10;
      const ready = Boolean(f.bank) && numOk;
      const why = !f.bank
        ? isMomo
          ? "Choose a mobile money wallet to continue."
          : "Choose a bank to continue."
        : !numOk
        ? isMomo
          ? "Enter a 10-digit mobile number starting with 0."
          : "Enter all 10 digits of the account number to continue."
        : "";

      els.screenMain.innerHTML = `
        <div class="stack-fill">
          <div class="seg-tabs" role="tablist" aria-label="Transfer method">
            <button type="button" class="seg-tab" role="tab" data-send-ch="bank" aria-selected="${!isMomo}">Bank account</button>
            <button type="button" class="seg-tab" role="tab" data-send-ch="momo" aria-selected="${isMomo}">Mobile Money</button>
          </div>

          <div class="solid-card">
            <button type="button" class="detail-row" id="chooseBankBtn">
              <div class="detail-main">
                <p class="caption">${isMomo ? "MoMo wallet" : "Bank"}</p>
                <p class="detail-name">${escapeHtml(f.bank || (isMomo ? "Choose wallet" : "Choose bank"))}</p>
              </div>
              ${ICONS.chevron}
            </button>
          </div>

          <div class="big-entry-box">
            <span class="caption">${isMomo ? "10-digit MoMo number" : "10-digit account number"}</span>
            <div class="big-digits tabular">${escapeHtml(f.accountDigits || "••••••••••")}</div>
            <span class="field-hint">${isMomo ? "Example: 0542871934" : "Example: 1000200030"}</span>
          </div>

          ${renderKeypadHtml()}

          <div>
            <button type="button" class="btn btn--primary" id="checkRecipientBtn" ${ready ? "" : "disabled"}>
              Check recipient
            </button>
            ${why ? renderWhyLine(why) : ""}
          </div>
        </div>
      `;

      els.screenMain.querySelectorAll("[data-send-ch]").forEach((btn) => {
        btn.addEventListener("click", () => {
          const next = btn.dataset.sendCh;
          if (f.channel === next) return;
          f.channel = next;
          f.bank = next === "momo" ? MOMO_WALLETS[0] : "";
          f.accountDigits = "";
          renderSendRecipient();
        });
      });

      document.getElementById("chooseBankBtn")?.addEventListener("click", () => go("choose-bank"));

      bindKeypad((k) => {
        if (k === "backspace") f.accountDigits = f.accountDigits.slice(0, -1);
        else if (f.accountDigits.length < 10 && /^\d$/.test(k)) f.accountDigits += k;
        renderSendRecipient();
      });

      document.getElementById("checkRecipientBtn")?.addEventListener("click", () => {
        f.recipientFound = lookupRecipient(f.accountDigits, f.bank, f.channel, state.user.fullName);
        go("send-check");
      });
    }

    function renderChooseBank() {
      const options = state.flow.channel === "momo" ? MOMO_WALLETS : FICTIONAL_BANKS;
      els.screenMain.innerHTML = `
        <div class="solid-card">
          ${options
            .map(
              (b) => `
              <button type="button" class="detail-row" data-bank-name="${escapeHtml(b)}">
                <div class="detail-main">
                  <p class="detail-name">${escapeHtml(b)}</p>
                  <p class="detail-sub">${state.flow.channel === "momo" ? "Instant mobile wallet" : "Instant local transfer"}</p>
                </div>
                ${state.flow.bank === b ? ICONS.tick : ICONS.chevron}
              </button>
            `
            )
            .join("")}
        </div>
      `;
      els.screenMain.querySelectorAll("[data-bank-name]").forEach((btn) => {
        btn.addEventListener("click", () => {
          state.flow.bank = btn.dataset.bankName;
          go("send-recipient", { push: false });
        });
      });
    }

    function renderSendCheck() {
      const res = state.flow.recipientFound;
      if (res?.found) {
        els.screenMain.innerHTML = `
          <div class="stack-fill">
            <div class="center-state">
              <div class="state-circle state-circle--success">${ICONS.tick}</div>
              <h2 class="welcome-title" style="font-size:1.35em;">Account found</h2>
            </div>

            <div class="summary-card">
              <div class="summary-row"><span class="summary-label">Recipient</span><span class="summary-val">${escapeHtml(res.name)}</span></div>
              <div class="summary-row"><span class="summary-label">${state.flow.channel === "momo" ? "Wallet" : "Bank"}</span><span class="summary-val">${escapeHtml(res.bank)}</span></div>
              <div class="summary-row"><span class="summary-label">Account number</span><span class="summary-val tabular">${escapeHtml(maskAccount(res.accountNumber))}</span></div>
            </div>

            <div class="notice notice--info">
              ${ICONS.info}
              <span>Check that the name matches who you intend to pay.</span>
            </div>

            <div class="spacer"></div>
            <div class="stack-sm">
              <button type="button" class="btn btn--primary" id="checkContinueBtn">Continue</button>
              <button type="button" class="btn btn--secondary" id="checkEditBtn">Edit recipient details</button>
            </div>
          </div>
        `;
        document.getElementById("checkContinueBtn")?.addEventListener("click", () => go("send-amount"));
        document.getElementById("checkEditBtn")?.addEventListener("click", () => go("send-recipient", { push: false }));
      } else {
        els.screenMain.innerHTML = `
          <div class="stack-fill">
            <div class="center-state">
              <div class="state-circle state-circle--failed">${ICONS.cross}</div>
              <h2 class="welcome-title" style="font-size:1.35em;">We could not find this account</h2>
              <p class="caption">No money has been deducted.</p>
            </div>
            <div class="notice notice--error">
              ${ICONS.warn}
              <span>Check the 10-digit number and bank, then try again.</span>
            </div>
            <div class="spacer"></div>
            <div class="stack-sm">
              <button type="button" class="btn btn--primary" id="notFoundEditBtn">Edit recipient details</button>
              <button type="button" class="btn btn--secondary" id="notFoundHelpBtn">Get help</button>
            </div>
          </div>
        `;
        document.getElementById("notFoundEditBtn")?.addEventListener("click", () => go("send-recipient", { push: false }));
        document.getElementById("notFoundHelpBtn")?.addEventListener("click", () => go("profile-help"));
      }
    }

    function renderSendAmount() {
      const f = state.flow;
      const check = validateTransferAmount(f.amountStr, state.balance);
      const previewFee = calculateFee("transfer", Number(f.amountStr) || 0);

      els.screenMain.innerHTML = `
        <div class="stack-fill">
          <div class="big-entry-box">
            <span class="caption">Amount</span>
            <div class="big-amount tabular">GH₵ ${escapeHtml(f.amountStr || "0.00")}</div>
            <span class="field-hint tabular">
              Available ${escapeHtml(formatMoney(state.balance))}, fee ${escapeHtml(formatMoney(previewFee))} added next
            </span>
          </div>

          <div class="chip-row" aria-label="Quick amount choices">
            ${[50, 100, 250]
              .map(
                (v) =>
                  `<button type="button" class="chip" data-quick-amt="${v}" aria-pressed="${Number(f.amountStr) === v}">GH₵ ${v}</button>`
              )
              .join("")}
          </div>

          <div class="field">
            <label class="field-label" for="sendNoteInput">Note (optional)</label>
            <input class="input" id="sendNoteInput" type="text" maxlength="50" value="${escapeHtml(f.note)}" placeholder="e.g., Lunch split" />
          </div>

          ${renderKeypadHtml({ showDecimal: true })}

          <div>
            <button type="button" class="btn btn--primary" id="sendReviewBtn" ${check.valid ? "" : "disabled"}>
              Review Transfer
            </button>
            ${!check.valid ? renderWhyLine(check.reason) : ""}
          </div>
        </div>
      `;

      els.screenMain.querySelectorAll("[data-quick-amt]").forEach((btn) => {
        btn.addEventListener("click", () => {
          f.amountStr = btn.dataset.quickAmt;
          renderSendAmount();
        });
      });

      document.getElementById("sendNoteInput")?.addEventListener("input", (e) => {
        f.note = e.target.value;
      });

      bindKeypad((k) => {
        if (k === "backspace") f.amountStr = f.amountStr.slice(0, -1);
        else if (k === ".") {
          if (!f.amountStr.includes(".")) f.amountStr = (f.amountStr || "0") + ".";
        } else if (/^\d$/.test(k)) {
          const [, dec] = f.amountStr.split(".");
          if (dec !== undefined && dec.length >= 2) return;
          if (f.amountStr === "0") f.amountStr = k;
          else if (f.amountStr.length < 9) f.amountStr += k;
        }
        renderSendAmount();
      });

      document.getElementById("sendReviewBtn")?.addEventListener("click", () => {
        const res = validateTransferAmount(f.amountStr, state.balance);
        if (!res.valid) return;
        f.fee = res.fee;
        f.total = res.total;
        go("send-review");
      });
    }

    function renderSendReview() {
      const f = state.flow;
      const rec = f.recipientFound;
      const amt = Number(f.amountStr) || 0;

      els.screenMain.innerHTML = `
        <div class="stack-fill">
          <div class="summary-card">
            <div class="detail-row" style="padding:4px 0 12px; min-height:0;">
              <span class="avatar-circle">${escapeHtml(initialsOf(rec.name))}</span>
              <div class="detail-main">
                <p class="detail-name">${escapeHtml(rec.name)}</p>
                <p class="detail-sub">Recipient</p>
              </div>
              <button type="button" class="link-btn" id="reviewEditRecipientBtn">Edit</button>
            </div>
            <div class="summary-row"><span class="summary-label">Sender</span><span class="summary-val">${escapeHtml(state.user.fullName)}, ${escapeHtml(state.user.accountName)} ${escapeHtml(maskAccount(state.user.accountNumber))}</span></div>
            <div class="summary-row"><span class="summary-label">${f.channel === "momo" ? "Recipient wallet" : "Recipient bank"}</span><span class="summary-val">${escapeHtml(rec.bank)}</span></div>
            <div class="summary-row"><span class="summary-label">Recipient account</span><span class="summary-val tabular">${escapeHtml(maskAccount(rec.accountNumber))}</span></div>
            ${f.note ? `<div class="summary-row"><span class="summary-label">Note</span><span class="summary-val">${escapeHtml(f.note)}</span></div>` : ""}
            <div class="summary-row"><span class="summary-label">Amount</span><span class="summary-val tabular">${escapeHtml(formatMoney(amt))}</span></div>
            <div class="summary-row"><span class="summary-label">Transfer fee</span><span class="summary-val tabular">${escapeHtml(formatMoney(f.fee))}</span></div>
            <div class="summary-total-row">
              <span class="summary-total-label">Total deducted</span>
              <span class="summary-total-val tabular">${escapeHtml(formatMoney(f.total))}</span>
            </div>
          </div>

          <div class="notice notice--info">
            ${ICONS.info}
            <span>Please check the name and the total. Fees are never hidden. You will confirm with your PIN next.</span>
          </div>

          <button type="button" class="btn btn--primary" id="reviewConfirmTransferBtn">Confirm Transfer</button>
          <div class="spacer"></div>
          <button type="button" class="btn btn--secondary" id="reviewCancelTransferBtn">Cancel</button>
        </div>
      `;

      document.getElementById("reviewEditRecipientBtn")?.addEventListener("click", () => {
        go("send-recipient", { push: false });
      });
      document.getElementById("reviewConfirmTransferBtn")?.addEventListener("click", () => {
        f.pinInput = "";
        f.pinError = "";
        f.connectionError = "";
        go("confirm-pin");
      });
      document.getElementById("reviewCancelTransferBtn")?.addEventListener("click", openCancelPaymentDialog);
    }

    /* ----------------------------------------------------------------------
       Pay Bills Flow
       ---------------------------------------------------------------------- */
    function renderBillsCategory() {
      els.screenMain.innerHTML = `
        <div class="solid-card">
          ${BILL_CATEGORIES.map(
            (cat) => `
              <button type="button" class="detail-row" data-bill-cat="${cat.id}">
                <span class="tile-chip">${ICONS.bills}</span>
                <div class="detail-main">
                  <p class="detail-name">${escapeHtml(cat.name)}</p>
                  <p class="detail-sub">${escapeHtml(cat.desc)}</p>
                </div>
                ${ICONS.chevron}
              </button>
            `
          ).join("")}
        </div>
      `;
      els.screenMain.querySelectorAll("[data-bill-cat]").forEach((btn) => {
        btn.addEventListener("click", () => {
          state.flow.categoryId = btn.dataset.billCat;
          state.flow.providerSearch = "";
          go("bills-provider");
        });
      });
    }

    function renderBillsProvider() {
      const f = state.flow;
      const list = BILL_PROVIDERS[f.categoryId] || [];
      const q = (f.providerSearch || "").trim().toLowerCase();
      const filtered = list.filter(
        (p) => !q || p.name.toLowerCase().includes(q) || p.desc.toLowerCase().includes(q)
      );

      els.screenMain.innerHTML = `
        <div class="stack">
          <div class="field">
            <label class="sr-only" for="billProviderSearch">Search providers</label>
            <input class="input" id="billProviderSearch" type="search" value="${escapeHtml(f.providerSearch || "")}" placeholder="Search service provider" />
          </div>
          <div class="solid-card">
            ${
              filtered.length
                ? filtered
                    .map(
                      (p) => `
                    <button type="button" class="detail-row" data-provider-id="${p.id}">
                      <div class="detail-main">
                        <p class="detail-name">${escapeHtml(p.name)}</p>
                        <p class="detail-sub">${escapeHtml(p.desc)}</p>
                      </div>
                      ${ICONS.chevron}
                    </button>
                  `
                    )
                    .join("")
                : `<div style="padding:14px;" class="caption">No matching providers.</div>`
            }
          </div>
        </div>
      `;

      document.getElementById("billProviderSearch")?.addEventListener("input", (e) => {
        f.providerSearch = e.target.value;
        const pos = e.target.selectionStart;
        renderBillsProvider();
        const inp = document.getElementById("billProviderSearch");
        if (inp) {
          inp.focus();
          if (typeof pos === "number") inp.setSelectionRange(pos, pos);
        }
      });

      els.screenMain.querySelectorAll("[data-provider-id]").forEach((btn) => {
        btn.addEventListener("click", () => {
          const p = list.find((x) => x.id === btn.dataset.providerId);
          if (!p) return;
          f.provider = p;
          f.optionChip =
            f.categoryId === "electricity"
              ? "Prepaid"
              : f.categoryId === "internet"
              ? "Home 20 Mbps"
              : "";
          f.customerDigits = "";
          f.customerLookup = null;
          go("bills-details");
        });
      });
    }

    function renderBillsDetails() {
      const f = state.flow;
      const isElec = f.categoryId === "electricity";
      const isNet = f.categoryId === "internet";
      const refLabel = isElec ? "Meter number" : "Customer reference";
      const chips = isElec
        ? ["Prepaid", "Postpaid"]
        : isNet
        ? ["Home 20 Mbps", "Home 50 Mbps"]
        : [];

      const lookup = f.customerDigits.length === 10 ? lookupCustomerRef(f.customerDigits, state.user.fullName) : null;
      f.customerLookup = lookup;
      const found = Boolean(lookup?.found);
      const why =
        f.customerDigits.length < 10
          ? `Enter a 10-digit ${refLabel.toLowerCase()} to continue.`
          : !found
          ? "A valid customer record is required to continue."
          : "";

      els.screenMain.innerHTML = `
        <div class="stack-fill">
          <div class="solid-card">
            <div class="detail-row">
              <div class="detail-main">
                <p class="caption">Provider</p>
                <p class="detail-name">${escapeHtml(f.provider?.name || "")}</p>
              </div>
              <button type="button" class="link-btn" id="billChangeProviderBtn">Change</button>
            </div>
          </div>

          ${
            chips.length
              ? `<div class="chip-row" role="group" aria-label="${isElec ? "Account type" : "Plan"}">
                  ${chips
                    .map(
                      (c) =>
                        `<button type="button" class="chip" data-bill-opt="${c}" aria-pressed="${f.optionChip === c}">${c}</button>`
                    )
                    .join("")}
                </div>`
              : ""
          }

          <div class="big-entry-box">
            <span class="caption">${refLabel}</span>
            <div class="big-digits tabular">${escapeHtml(f.customerDigits || "••••••••••")}</div>
            <span class="field-hint">Example: 0542871934</span>
          </div>

          ${
            lookup
              ? found
                ? `<div class="notice notice--success">${ICONS.tick}<span>Found: ${escapeHtml(lookup.name)}, ${refLabel} ending ${escapeHtml(lookup.ref.slice(-4))}</span></div>`
                : `<div class="notice notice--error">${ICONS.cross}<span>No customer found for this number. Check your bill and try again.</span></div>`
              : ""
          }

          ${renderKeypadHtml()}

          <div>
            <button type="button" class="btn btn--primary" id="billDetailsContinueBtn" ${found ? "" : "disabled"}>
              Continue
            </button>
            ${why ? renderWhyLine(why) : ""}
          </div>
        </div>
      `;

      document.getElementById("billChangeProviderBtn")?.addEventListener("click", () => {
        go("bills-provider", { push: false });
      });

      els.screenMain.querySelectorAll("[data-bill-opt]").forEach((btn) => {
        btn.addEventListener("click", () => {
          f.optionChip = btn.dataset.billOpt;
          renderBillsDetails();
        });
      });

      bindKeypad((k) => {
        if (k === "backspace") f.customerDigits = f.customerDigits.slice(0, -1);
        else if (f.customerDigits.length < 10 && /^\d$/.test(k)) f.customerDigits += k;
        renderBillsDetails();
      });

      document.getElementById("billDetailsContinueBtn")?.addEventListener("click", () => {
        if (!found) return;
        f.amountStr = "";
        go("bills-amount");
      });
    }

    function renderBillsAmount() {
      const f = state.flow;
      const check = validateBillAmount(f.amountStr, state.balance);

      els.screenMain.innerHTML = `
        <div class="stack-fill">
          <div class="big-entry-box">
            <span class="caption">Payment amount</span>
            <div class="big-amount tabular">GH₵ ${escapeHtml(f.amountStr || "0.00")}</div>
            <span class="field-hint tabular">
              Available ${escapeHtml(formatMoney(state.balance))}, service fee GH₵ 2.00 added next
            </span>
          </div>

          <div class="chip-row">
            ${[50, 100, 200]
              .map(
                (v) =>
                  `<button type="button" class="chip" data-bill-quick="${v}" aria-pressed="${Number(f.amountStr) === v}">GH₵ ${v}</button>`
              )
              .join("")}
          </div>

          ${renderKeypadHtml({ showDecimal: true })}

          <div>
            <button type="button" class="btn btn--primary" id="billReviewBtn" ${check.valid ? "" : "disabled"}>
              Review Payment
            </button>
            ${!check.valid ? renderWhyLine(check.reason) : ""}
          </div>
        </div>
      `;

      els.screenMain.querySelectorAll("[data-bill-quick]").forEach((btn) => {
        btn.addEventListener("click", () => {
          f.amountStr = btn.dataset.billQuick;
          renderBillsAmount();
        });
      });

      bindKeypad((k) => {
        if (k === "backspace") f.amountStr = f.amountStr.slice(0, -1);
        else if (k === ".") {
          if (!f.amountStr.includes(".")) f.amountStr = (f.amountStr || "0") + ".";
        } else if (/^\d$/.test(k)) {
          const [, dec] = f.amountStr.split(".");
          if (dec !== undefined && dec.length >= 2) return;
          if (f.amountStr === "0") f.amountStr = k;
          else if (f.amountStr.length < 9) f.amountStr += k;
        }
        renderBillsAmount();
      });

      document.getElementById("billReviewBtn")?.addEventListener("click", () => {
        const res = validateBillAmount(f.amountStr, state.balance);
        if (!res.valid) return;
        f.fee = res.fee;
        f.total = res.total;
        go("bills-review");
      });
    }

    function renderBillsReview() {
      const f = state.flow;
      const cat = BILL_CATEGORIES.find((c) => c.id === f.categoryId);
      const refLabel = f.categoryId === "electricity" ? "Meter number" : "Customer reference";
      const amt = Number(f.amountStr) || 0;

      els.screenMain.innerHTML = `
        <div class="stack-fill">
          <div class="summary-card">
            <div class="summary-row"><span class="summary-label">Category</span><span class="summary-val">${escapeHtml(cat?.name || "")}</span></div>
            <div class="summary-row"><span class="summary-label">Provider</span><span class="summary-val">${escapeHtml(f.provider?.name || "")}</span></div>
            <div class="summary-row"><span class="summary-label">${refLabel}</span><span class="summary-val tabular">${escapeHtml(maskAccount(f.customerDigits))}</span></div>
            ${
              f.optionChip
                ? `<div class="summary-row"><span class="summary-label">${f.categoryId === "electricity" ? "Account type" : "Plan"}</span><span class="summary-val">${escapeHtml(f.optionChip)}</span></div>`
                : ""
            }
            <div class="summary-row"><span class="summary-label">Customer name</span><span class="summary-val">${escapeHtml(f.customerLookup?.name || "")}</span></div>
            <div class="summary-row"><span class="summary-label">Paid from</span><span class="summary-val">${escapeHtml(state.user.accountName)} ${escapeHtml(maskAccount(state.user.accountNumber))}</span></div>
            <div class="summary-row"><span class="summary-label">Amount</span><span class="summary-val tabular">${escapeHtml(formatMoney(amt))}</span></div>
            <div class="summary-row"><span class="summary-label">Service fee</span><span class="summary-val tabular">${escapeHtml(formatMoney(f.fee))}</span></div>
            <div class="summary-total-row">
              <span class="summary-total-label">Total payment</span>
              <span class="summary-total-val tabular">${escapeHtml(formatMoney(f.total))}</span>
            </div>
          </div>

          <button type="button" class="btn btn--primary" id="billConfirmBtn">Confirm Payment</button>
          <div class="spacer"></div>
          <button type="button" class="btn btn--secondary" id="billCancelBtn">Cancel</button>
        </div>
      `;

      document.getElementById("billConfirmBtn")?.addEventListener("click", () => {
        f.pinInput = "";
        f.pinError = "";
        f.connectionError = "";
        go("confirm-pin");
      });
      document.getElementById("billCancelBtn")?.addEventListener("click", openCancelPaymentDialog);
    }

    /* ----------------------------------------------------------------------
       Airtime & Data Bundles (Consolidated into one rich screen)
       ---------------------------------------------------------------------- */
    function renderAirtimeDetails() {
      const f = state.flow;
      const isData = f.airtimeMode === "data";
      const activeBundle = DATA_BUNDLES.find((b) => b.id === f.selectedBundleId) || DATA_BUNDLES[0];
      if (isData) f.amountStr = String(activeBundle.price);
      const check = validateAirtimeInput(f.phoneDigits, f.amountStr, state.balance);

      els.screenMain.innerHTML = `
        <div class="stack-fill">
          <div class="seg-tabs" role="tablist" aria-label="Purchase type">
            <button type="button" class="seg-tab" role="tab" data-air-mode="airtime" aria-selected="${!isData}">Airtime</button>
            <button type="button" class="seg-tab" role="tab" data-air-mode="data" aria-selected="${isData}">Data Bundles</button>
          </div>

          <div class="solid-card solid-card--pad stack">
            <div class="field">
              <label class="field-label" for="airNetworkSelect">Network</label>
              <select class="select" id="airNetworkSelect">
                ${NETWORKS.map((n) => `<option value="${n}" ${f.network === n ? "selected" : ""}>${n}</option>`).join("")}
              </select>
            </div>

            <div class="field">
              <label class="field-label" for="airPhoneInput">Phone number</label>
              <input
                class="input tabular"
                id="airPhoneInput"
                type="tel"
                inputmode="numeric"
                maxlength="10"
                value="${escapeHtml(f.phoneDigits)}"
                placeholder="0245550101"
              />
              <span class="field-hint">10 digits starting with 0</span>
            </div>

            ${
              !isData
                ? `
                <div class="field">
                  <label class="field-label" for="airAmountInput">Amount (GH₵)</label>
                  <input
                    class="input tabular"
                    id="airAmountInput"
                    type="text"
                    inputmode="decimal"
                    value="${escapeHtml(f.amountStr)}"
                    placeholder="0.00"
                  />
                  <span class="field-hint tabular">Available ${escapeHtml(formatMoney(state.balance))} · Fee GH₵ 0.00</span>
                </div>
                <div class="chip-row">
                  ${[5, 10, 20, 50]
                    .map(
                      (v) =>
                        `<button type="button" class="chip" data-air-quick="${v}" aria-pressed="${Number(f.amountStr) === v}">GH₵ ${v}</button>`
                    )
                    .join("")}
                </div>
                `
                : `
                <div class="field">
                  <span class="field-label">Select bundle</span>
                  <div class="bundle-grid">
                    ${DATA_BUNDLES.map(
                      (b) => `
                        <button type="button" class="bundle-card" data-bundle-id="${b.id}" aria-pressed="${f.selectedBundleId === b.id}">
                          <strong style="font-size:1em;">${b.label}</strong>
                          <span class="caption">${b.validity} · <strong class="tabular">GH₵ ${b.price}</strong></span>
                        </button>
                      `
                    ).join("")}
                  </div>
                  <span class="field-hint tabular">Available ${escapeHtml(formatMoney(state.balance))} · Fee GH₵ 0.00</span>
                </div>
                `
            }
          </div>

          <div class="spacer"></div>
          <div>
            <button type="button" class="btn btn--primary" id="airReviewBtn" ${check.valid ? "" : "disabled"}>
              Review Purchase
            </button>
            <div id="airWhyWrap">${!check.valid ? renderWhyLine(check.reason) : ""}</div>
          </div>
        </div>
      `;

      function syncAirtimeStateUI() {
        const res = validateAirtimeInput(f.phoneDigits, f.amountStr, state.balance);
        const btn = document.getElementById("airReviewBtn");
        const whyWrap = document.getElementById("airWhyWrap");
        if (btn) btn.disabled = !res.valid;
        if (whyWrap) whyWrap.innerHTML = !res.valid ? renderWhyLine(res.reason) : "";
      }

      els.screenMain.querySelectorAll("[data-air-mode]").forEach((btn) => {
        btn.addEventListener("click", () => {
          f.airtimeMode = btn.dataset.airMode;
          if (f.airtimeMode === "airtime") f.amountStr = "";
          renderAirtimeDetails();
        });
      });

      els.screenMain.querySelectorAll("[data-bundle-id]").forEach((btn) => {
        btn.addEventListener("click", () => {
          f.selectedBundleId = btn.dataset.bundleId;
          renderAirtimeDetails();
        });
      });

      document.getElementById("airNetworkSelect")?.addEventListener("change", (e) => {
        f.network = e.target.value;
      });
      document.getElementById("airPhoneInput")?.addEventListener("input", (e) => {
        f.phoneDigits = e.target.value.replace(/\D/g, "").slice(0, 10);
        syncAirtimeStateUI();
      });
      document.getElementById("airAmountInput")?.addEventListener("input", (e) => {
        f.amountStr = e.target.value.replace(/[^\d.]/g, "");
        syncAirtimeStateUI();
      });
      els.screenMain.querySelectorAll("[data-air-quick]").forEach((btn) => {
        btn.addEventListener("click", () => {
          f.amountStr = btn.dataset.airQuick;
          renderAirtimeDetails();
        });
      });

      document.getElementById("airReviewBtn")?.addEventListener("click", () => {
        const res = validateAirtimeInput(f.phoneDigits, f.amountStr, state.balance);
        if (!res.valid) return;
        f.fee = 0;
        f.total = res.total;
        go("airtime-review");
      });
    }

    function renderAirtimeReview() {
      const f = state.flow;
      const isData = f.airtimeMode === "data";
      const bundle = DATA_BUNDLES.find((b) => b.id === f.selectedBundleId);
      const amt = Number(f.amountStr) || 0;

      els.screenMain.innerHTML = `
        <div class="stack-fill">
          <div class="summary-card">
            <div class="summary-row"><span class="summary-label">Network</span><span class="summary-val">${escapeHtml(f.network)}</span></div>
            ${
              isData && bundle
                ? `<div class="summary-row"><span class="summary-label">Data bundle</span><span class="summary-val">${escapeHtml(bundle.label)} (${escapeHtml(bundle.validity)})</span></div>`
                : ""
            }
            <div class="summary-row"><span class="summary-label">Phone number</span><span class="summary-val tabular">${escapeHtml(f.phoneDigits)}</span></div>
            <div class="summary-row"><span class="summary-label">Paid from</span><span class="summary-val">${escapeHtml(state.user.accountName)} ${escapeHtml(maskAccount(state.user.accountNumber))}</span></div>
            <div class="summary-row"><span class="summary-label">Amount</span><span class="summary-val tabular">${escapeHtml(formatMoney(amt))}</span></div>
            <div class="summary-row"><span class="summary-label">Fee</span><span class="summary-val tabular">GH₵ 0.00</span></div>
            <div class="summary-total-row">
              <span class="summary-total-label">Total deducted</span>
              <span class="summary-total-val tabular">${escapeHtml(formatMoney(f.total))}</span>
            </div>
          </div>

          <button type="button" class="btn btn--primary" id="airConfirmBtn">Confirm Purchase</button>
          <div class="spacer"></div>
          <button type="button" class="btn btn--secondary" id="airCancelBtn">Cancel</button>
        </div>
      `;
      document.getElementById("airConfirmBtn")?.addEventListener("click", () => {
        f.pinInput = "";
        f.pinError = "";
        f.connectionError = "";
        go("confirm-pin");
      });
      document.getElementById("airCancelBtn")?.addEventListener("click", openCancelPaymentDialog);
    }

    /* ----------------------------------------------------------------------
       Confirm Transaction PIN, Processing & Result States
       ---------------------------------------------------------------------- */
    function getFlowPayeeName() {
      const f = state.flow;
      if (f.kind === "transfer") return f.recipientFound?.name || "Recipient";
      if (f.kind === "bill") return f.provider?.name || "Provider";
      if (f.airtimeMode === "data") {
        const b = DATA_BUNDLES.find((x) => x.id === f.selectedBundleId);
        return `${f.network} (${b ? b.label : "Data"})`;
      }
      return f.network;
    }

    function getFlowNoun(cap = false) {
      const w =
        state.flow.kind === "transfer"
          ? "transfer"
          : state.flow.kind === "bill"
          ? "payment"
          : "purchase";
      return cap ? w[0].toUpperCase() + w.slice(1) : w;
    }

    function renderConfirmPin() {
      const f = state.flow;
      const payee = getFlowPayeeName();
      const ready = f.pinInput.length === 4;

      els.screenMain.innerHTML = `
        <div class="stack-fill">
          <div class="pin-paying-box">
            <p class="hero-label">Paying ${escapeHtml(payee)}</p>
            <p class="pin-paying-total tabular">${escapeHtml(formatMoney(f.total))}</p>
          </div>

          ${
            f.connectionError
              ? `<div class="notice notice--error" role="alert">
                  ${ICONS.warn}
                  <div style="flex:1;">
                    <span>${escapeHtml(f.connectionError)}</span>
                    <div style="margin-top:8px;">
                      <button type="button" class="btn btn--primary btn--small" id="pinRetryConnBtn">Retry</button>
                    </div>
                  </div>
                </div>`
              : ""
          }

          ${
            f.pinError
              ? `<div class="notice notice--error" role="alert">${ICONS.warn}<span>${escapeHtml(f.pinError)}</span></div>`
              : ""
          }

          <div class="solid-card solid-card--pad stack-sm" style="text-align:center;">
            <span class="caption">Enter your 4-digit PIN</span>
            ${renderPinDotsHtml(f.pinInput.length)}
          </div>

          ${renderKeypadHtml()}

          <div class="stack-sm">
            <button type="button" class="btn btn--primary" id="pinAuthoriseBtn" ${ready ? "" : "disabled"}>
              Authorise ${escapeHtml(formatMoney(f.total))}
            </button>
            ${!ready ? renderWhyLine("Enter all 4 PIN digits to authorise.") : ""}
            <button type="button" class="btn btn--text" id="pinCancelBtn">Cancel</button>
            <p class="caption" style="text-align:center;">Simulated demo account, no real charge.</p>
          </div>
        </div>
      `;

      bindKeypad((k) => {
        f.pinError = "";
        if (k === "backspace") f.pinInput = f.pinInput.slice(0, -1);
        else if (f.pinInput.length < 4 && /^\d$/.test(k)) f.pinInput += k;
        renderConfirmPin();
      });

      document.getElementById("pinRetryConnBtn")?.addEventListener("click", () => {
        state.simulatorOutcome = "auto";
        syncThemeAndDisplayAttrs();
        f.connectionError = "";
        renderConfirmPin();
      });

      document.getElementById("pinCancelBtn")?.addEventListener("click", openCancelPaymentDialog);

      document.getElementById("pinAuthoriseBtn")?.addEventListener("click", () => {
        if (state.simulatorOutcome === "drop_before_pin") {
          f.connectionError = "No connection. Nothing was sent and no money has left your account.";
          renderConfirmPin();
          return;
        }
        if (f.pinInput !== state.user.pin) {
          state.signinAttemptsLeft -= 1;
          f.pinInput = "";
          if (state.signinAttemptsLeft <= 0) {
            state.signedIn = false;
            go("signin-paused", { push: false });
            return;
          }
          const word = state.signinAttemptsLeft === 1 ? "1 try left" : `${state.signinAttemptsLeft} tries left`;
          f.pinError = `That PIN is not right. Nothing has been sent. ${word}.`;
          renderConfirmPin();
          return;
        }

        startProcessing();
      });
    }

    function startProcessing() {
      clearProcessingTimers();
      const f = state.flow;
      f.processingStep = 1;
      f.outcome = resolveAutomaticOutcome(f.kind, f.provider?.name, state.simulatorOutcome);
      state.simulatorOutcome = "auto";
      syncThemeAndDisplayAttrs();

      go("processing", { push: false });

      processingTimers.push(
        setTimeout(() => {
          f.processingStep = 2;
          if (state.screen === "processing") renderProcessing();
        }, 550)
      );
      processingTimers.push(
        setTimeout(() => {
          f.processingStep = 3;
          if (state.screen === "processing") renderProcessing();
        }, 1100)
      );
      processingTimers.push(
        setTimeout(() => {
          finalizeFlowOutcome();
        }, 1650)
      );
    }

    function renderProcessing() {
      const f = state.flow;
      const nounCap = getFlowNoun(true);
      const noun = getFlowNoun(false);
      const amt = Number(f.amountStr) || 0;

      els.screenMain.innerHTML = `
        <div class="stack-fill" style="justify-content:center;">
          <div class="center-state">
            <div class="spinner-ring" aria-hidden="true"></div>
            <h1 class="welcome-title" style="font-size:1.4em;">Processing ${nounCap}</h1>
            <p class="caption">Please wait. Do not close the app or repeat the ${noun}.</p>
          </div>

          <div class="summary-card">
            <div class="summary-row"><span class="summary-label">Recipient</span><span class="summary-val">${escapeHtml(getFlowPayeeName())}</span></div>
            <div class="summary-row"><span class="summary-label">Amount</span><span class="summary-val tabular">${escapeHtml(formatMoney(amt))}</span></div>
            <div class="summary-total-row">
              <span class="summary-total-label">Total</span>
              <span class="summary-total-val tabular">${escapeHtml(formatMoney(f.total))}</span>
            </div>
          </div>

          <div class="stack-sm">
            <div class="step-bar" aria-label="Step ${f.processingStep} of 3">
              <span class="step-seg ${f.processingStep >= 1 ? "step-seg--on" : ""}"></span>
              <span class="step-seg ${f.processingStep >= 2 ? "step-seg--on" : ""}"></span>
              <span class="step-seg ${f.processingStep >= 3 ? "step-seg--on" : ""}"></span>
            </div>
            <p class="caption" style="text-align:center;">Step ${f.processingStep} of 3</p>
          </div>

          <div class="notice notice--warning">
            ${ICONS.warn}
            <span>Do not submit the same ${noun} again while the status is being checked.</span>
          </div>
        </div>
      `;
    }

    function finalizeFlowOutcome() {
      const f = state.flow;
      const amt = Number(f.amountStr) || 0;
      const ref = generateRef("NB-TXN");
      const nowStr = "Today, 09:42";
      let status = "Successful";

      if (f.outcome === "pending" || f.outcome === "pending_connection_lost") status = "Pending";
      else if (f.outcome === "failed_not_deducted" || f.outcome === "failed_deducted") status = "Failed";

      if (status === "Successful" || f.outcome === "failed_deducted") {
        state.balance = Math.max(0, Math.round((state.balance - f.total) * 100) / 100);
        // Auto-save round-up if enabled on successful outgoing payments
        if (status === "Successful" && state.autoSaveRoundUp && state.balance >= 2) {
          state.balance = Math.round((state.balance - 2) * 100) / 100;
          state.savingsBalance = Math.round((state.savingsBalance + 2) * 100) / 100;
        }
      }

      const newTx = {
        id: `tx-${Date.now()}`,
        ref,
        name: getFlowPayeeName(),
        type: f.kind === "transfer" ? "transfer" : f.kind === "bill" ? "payment" : "airtime",
        typeLabel:
          f.kind === "transfer"
            ? f.channel === "momo"
              ? "MoMo transfer"
              : "Transfer"
            : f.kind === "bill"
            ? `${BILL_CATEGORIES.find((c) => c.id === f.categoryId)?.name || "Bill"} bill`
            : f.airtimeMode === "data"
            ? "Data bundle"
            : "Airtime",
        direction: "out",
        amount: amt,
        fee: f.fee,
        total: f.total,
        status,
        date: nowStr,
        group: "Today",
        bank: f.kind === "transfer" ? f.recipientFound?.bank : undefined,
        accountNumber: f.kind === "transfer" ? f.recipientFound?.accountNumber : undefined,
        accountMasked: f.kind === "transfer" ? maskAccount(f.recipientFound?.accountNumber) : undefined,
        note: f.note || undefined,
        categoryName: f.kind === "bill" ? BILL_CATEGORIES.find((c) => c.id === f.categoryId)?.name : undefined,
        accountTypeOrPlan: f.kind === "bill" ? f.optionChip : undefined,
        customerRefLabel:
          f.kind === "bill" ? (f.categoryId === "electricity" ? "Meter number" : "Customer reference") : undefined,
        customerRefMasked: f.kind === "bill" ? maskAccount(f.customerDigits) : undefined,
        customerName: f.kind === "bill" ? f.customerLookup?.name : undefined,
        phoneMasked: f.kind === "airtime" ? maskAccount(f.phoneDigits) : undefined,
        failedDeducted: f.outcome === "failed_deducted",
        failureReason: f.outcome === "failed_not_deducted" ? "Network timeout" : undefined,
        refreshCount: 0,
      };

      state.transactions.unshift(newTx);
      f.resultTxId = newTx.id;

      if (status === "Pending") {
        state.alerts.unshift({
          id: `al-${Date.now()}`,
          kind: "pending",
          title: `${newTx.name} is pending`,
          subtitle: "Do not repeat it. Tap to track.",
          txId: newTx.id,
          unread: true,
          resolved: false,
        });
      }

      go("result", { push: false });
    }

    function renderResult() {
      const f = state.flow;
      const tx = state.transactions.find((t) => t.id === f.resultTxId);
      if (!tx) return go("home", { push: false });

      const nounCap = getFlowNoun(true);
      const noun = getFlowNoun(false);

      if (f.outcome === "success" || tx.status === "Successful") {
        const canSaveRecipient =
          f.kind === "transfer" &&
          tx.accountNumber &&
          !state.savedRecipients.some((r) => r.accountNumber === tx.accountNumber);

        els.screenMain.innerHTML = `
          <div class="stack-fill">
            <div class="center-state">
              <div class="state-circle state-circle--success">${ICONS.tick}</div>
              <h2 class="welcome-title" style="font-size:1.4em;">${nounCap} Successful</h2>
              <p class="caption">${escapeHtml(formatMoney(tx.total))} has been deducted from your ${escapeHtml(state.user.accountName)}.</p>
            </div>

            <div class="summary-card">
              <div class="summary-row"><span class="summary-label">Total deducted</span><span class="summary-val tabular">${escapeHtml(formatMoney(tx.total))}</span></div>
              <div class="summary-row"><span class="summary-label">Date</span><span class="summary-val">${escapeHtml(tx.date)}</span></div>
              <div class="summary-row"><span class="summary-label">Reference</span><span class="summary-val tabular">${escapeHtml(tx.ref)}</span></div>
            </div>

            ${
              state.autoSaveRoundUp
                ? `<div class="notice notice--success">${ICONS.tick}<span>Auto-save round-up moved GH₵ 2.00 into your Ember Savings Vault.</span></div>`
                : ""
            }

            <div class="spacer"></div>
            <div class="stack-sm">
              <button type="button" class="btn btn--primary" id="resViewReceiptBtn">View receipt</button>
              ${
                canSaveRecipient
                  ? `<button type="button" class="btn btn--secondary" id="resSaveRecBtn">Save ${escapeHtml(tx.name)} as a recipient</button>`
                  : ""
              }
              <button type="button" class="btn btn--secondary" id="resHomeBtn">Back to home</button>
            </div>
          </div>
        `;
        document.getElementById("resViewReceiptBtn")?.addEventListener("click", () => {
          state.activeTxId = tx.id;
          go("receipt");
        });
        document.getElementById("resSaveRecBtn")?.addEventListener("click", () => {
          state.savedRecipients.push({ name: tx.name, bank: tx.bank, accountNumber: tx.accountNumber });
          showToast(`${tx.name} saved to recipients`);
          renderResult();
        });
        document.getElementById("resHomeBtn")?.addEventListener("click", () => {
          resetFlow();
          state.historyStack = [];
          go("home", { push: false });
        });
      } else if (f.outcome === "pending" || f.outcome === "pending_connection_lost") {
        const lostBanner =
          f.outcome === "pending_connection_lost"
            ? `<div class="notice notice--pending" role="alert">${ICONS.warn}<span>Connection lost. We are reconnecting. Do not repeat this ${noun}.</span></div>`
            : "";

        els.screenMain.innerHTML = `
          <div class="stack-fill">
            ${lostBanner}
            <div class="center-state">
              <div class="state-circle state-circle--pending">${ICONS.clock}</div>
              <h2 class="welcome-title" style="font-size:1.4em;">${nounCap} Pending</h2>
              <p class="caption">We are still checking the status. Your balance may or may not change until this is confirmed.</p>
            </div>

            <div class="notice notice--warning">
              ${ICONS.warn}
              <span>Do not repeat this ${noun} until the status is confirmed. You can also check the status in History.</span>
            </div>

            <div class="summary-card">
              <div class="summary-row"><span class="summary-label">Last updated</span><span class="summary-val">${escapeHtml(tx.date)}</span></div>
              <div class="summary-row"><span class="summary-label">Reference</span><span class="summary-val tabular">${escapeHtml(tx.ref)}</span></div>
            </div>

            <div class="spacer"></div>
            <div class="stack-sm">
              <button type="button" class="btn btn--primary" id="resRefreshBtn">Refresh status</button>
              <button type="button" class="btn btn--secondary" id="resViewTxBtn">View transaction</button>
              <button type="button" class="btn btn--secondary" id="resHomeBtn">Back to home</button>
            </div>
          </div>
        `;
        document.getElementById("resRefreshBtn")?.addEventListener("click", () => {
          refreshPendingTransaction(tx, () => {
            if (tx.status === "Successful") f.outcome = "success";
            renderResult();
          });
        });
        document.getElementById("resViewTxBtn")?.addEventListener("click", () => {
          state.activeTxId = tx.id;
          go("tx-detail");
        });
        document.getElementById("resHomeBtn")?.addEventListener("click", () => {
          resetFlow();
          state.historyStack = [];
          go("home", { push: false });
        });
      } else if (f.outcome === "failed_not_deducted") {
        els.screenMain.innerHTML = `
          <div class="stack-fill">
            <div class="center-state">
              <div class="state-circle state-circle--failed">${ICONS.cross}</div>
              <h2 class="welcome-title" style="font-size:1.4em;">${nounCap} Failed</h2>
              <p class="caption">No money has been deducted from your account.</p>
            </div>

            <div class="summary-card">
              <div class="summary-row"><span class="summary-label">Amount attempted</span><span class="summary-val tabular">${escapeHtml(formatMoney(tx.total))}</span></div>
              <div class="summary-row"><span class="summary-label">Money deducted</span><span class="summary-val">No</span></div>
              <div class="summary-row"><span class="summary-label">Reason</span><span class="summary-val">${escapeHtml(tx.failureReason || "Network timeout")}</span></div>
            </div>

            <div class="spacer"></div>
            <div class="stack-sm">
              <button type="button" class="btn btn--primary" id="resTryAgainBtn">Try again</button>
              <button type="button" class="btn btn--secondary" id="resHomeBtn">Back to home</button>
              <button type="button" class="btn btn--secondary" id="resSupportBtn">Contact support</button>
            </div>
          </div>
        `;
        document.getElementById("resTryAgainBtn")?.addEventListener("click", () => {
          f.pinInput = "";
          f.pinError = "";
          f.connectionError = "";
          go("confirm-pin", { push: false });
        });
        document.getElementById("resHomeBtn")?.addEventListener("click", () => {
          resetFlow();
          state.historyStack = [];
          go("home", { push: false });
        });
        document.getElementById("resSupportBtn")?.addEventListener("click", () => go("profile-help"));
      } else {
        els.screenMain.innerHTML = `
          <div class="stack-fill">
            <div class="center-state">
              <div class="state-circle state-circle--failed">${ICONS.cross}</div>
              <h2 class="welcome-title" style="font-size:1.4em;">${nounCap} Failed</h2>
              <p class="caption">The amount was deducted and will be returned to your account. Expected within 1 business day (sample).</p>
            </div>

            <div class="summary-card">
              <div class="summary-row"><span class="summary-label">Amount</span><span class="summary-val tabular">${escapeHtml(formatMoney(tx.total))}</span></div>
              <div class="summary-row"><span class="summary-label">Money deducted</span><span class="summary-val">Yes</span></div>
              <div class="summary-row"><span class="summary-label">Reference</span><span class="summary-val tabular">${escapeHtml(tx.ref)}</span></div>
            </div>

            <div class="notice notice--error">
              ${ICONS.warn}
              <span>Do not retry. Quote reference ${escapeHtml(tx.ref)} to support.</span>
            </div>

            <div class="spacer"></div>
            <div class="stack-sm">
              <button type="button" class="btn btn--primary" id="resSupportBtn">Contact support</button>
              <button type="button" class="btn btn--secondary" id="resHomeBtn">Back to home</button>
            </div>
          </div>
        `;
        document.getElementById("resSupportBtn")?.addEventListener("click", () => go("profile-help"));
        document.getElementById("resHomeBtn")?.addEventListener("click", () => {
          resetFlow();
          state.historyStack = [];
          go("home", { push: false });
        });
      }
    }

    function refreshPendingTransaction(tx, onDone) {
      tx.refreshCount = (tx.refreshCount || 0) + 1;
      if (tx.refreshCount === 1) {
        showToast("Status is still pending. Check again in a moment.");
        onDone();
        return;
      }
      tx.status = "Successful";
      tx.date = "Today, 09:42";
      state.balance = Math.max(0, Math.round((state.balance - tx.total) * 100) / 100);
      const linkedAlert = state.alerts.find((a) => a.txId === tx.id);
      if (linkedAlert) linkedAlert.resolved = true;
      showToast(`${tx.name} confirmed as Successful.`);
      onDone();
    }

    /* ----------------------------------------------------------------------
       History, Statement Download, Transaction Detail & Receipt
       ---------------------------------------------------------------------- */
    function renderHistory() {
      const f = state.historyFilter;
      const filtered = filterHistoryTransactions(state.transactions, {
        query: state.historyQuery,
        type: f.type,
        status: f.status,
      });

      const totalIn = state.transactions
        .filter((t) => t.direction === "in" && t.status === "Successful")
        .reduce((acc, t) => acc + t.amount, 0);
      const totalOut = state.transactions
        .filter((t) => t.direction === "out" && t.status === "Successful")
        .reduce((acc, t) => acc + t.total, 0);

      const activeFilterCount = (f.type !== "all" ? 1 : 0) + (f.status !== "all" ? 1 : 0);
      const groups = ["Today", "This week", "Earlier"];

      els.screenMain.innerHTML = `
        <div class="stack">
          <div class="money-summary-bar">
            <div class="money-summary-box">
              <span class="caption">Money in</span>
              <strong class="tabular amt--success" style="display:block; margin-top:2px;">+${escapeHtml(formatMoney(totalIn))}</strong>
            </div>
            <div class="money-summary-box">
              <span class="caption">Money out</span>
              <strong class="tabular" style="display:block; margin-top:2px;">−${escapeHtml(formatMoney(totalOut))}</strong>
            </div>
          </div>

          <div style="display:flex; gap:8px;">
            <div class="field" style="flex:1;">
              <label class="sr-only" for="histSearchInput">Search transactions</label>
              <input
                class="input"
                id="histSearchInput"
                type="search"
                value="${escapeHtml(state.historyQuery)}"
                placeholder="Search transactions"
              />
            </div>
            <button type="button" class="btn btn--secondary btn--small" id="histFilterBtn" style="min-height:46px;">
              ${ICONS.filter}
              <span>Filter${activeFilterCount ? ` (${activeFilterCount})` : ""}</span>
            </button>
          </div>

          ${
            state.transactions.length === 0
              ? `<div class="solid-card solid-card--pad center-state">
                  <p class="section-title">No transactions yet</p>
                  <p class="caption">Your transfers, bill payments and airtime purchases will appear here.</p>
                </div>`
              : filtered.length === 0
              ? `<div class="solid-card solid-card--pad center-state">
                  <p class="section-title">No results</p>
                  <p class="caption">Try a different search term or clear your filters.</p>
                  <button type="button" class="btn btn--primary btn--small" id="histClearBtn">Clear search and filters</button>
                </div>`
              : groups
                  .map((grp) => {
                    const items = filtered.filter((tx) => tx.group === grp);
                    if (!items.length) return "";
                    return `
                      <section class="stack-sm">
                        <h2 class="section-title">${grp}</h2>
                        <div class="solid-card">
                          ${items
                            .map((tx) => {
                              const icon =
                                tx.type === "transfer"
                                  ? ICONS.send
                                  : tx.type === "received"
                                  ? ICONS.receive
                                  : tx.type === "airtime"
                                  ? ICONS.airtime
                                  : ICONS.bills;
                              return `
                                <button type="button" class="detail-row" data-hist-tx="${tx.id}">
                                  <span class="tile-chip">${icon}</span>
                                  <div class="detail-main">
                                    <p class="detail-name">${escapeHtml(tx.name)}</p>
                                    <p class="detail-sub">${escapeHtml(tx.typeLabel)} · ${escapeHtml(tx.date)}</p>
                                  </div>
                                  <div class="detail-right">
                                    <span class="tabular" style="font-weight:600; font-size:0.94em;">
                                      ${escapeHtml(formatSignedMoney(tx.amount, tx.direction))}
                                    </span>
                                    ${statusChipHtml(tx.status)}
                                  </div>
                                </button>
                              `;
                            })
                            .join("")}
                        </div>
                      </section>
                    `;
                  })
                  .join("")
          }

          <button type="button" class="btn btn--secondary" id="histDownloadStmtBtn">
            ${ICONS.download}
            <span>Download account statement (.txt)</span>
          </button>
        </div>
      `;

      document.getElementById("histSearchInput")?.addEventListener("input", (e) => {
        state.historyQuery = e.target.value;
        const pos = e.target.selectionStart;
        renderHistory();
        const inp = document.getElementById("histSearchInput");
        if (inp) {
          inp.focus();
          if (typeof pos === "number") inp.setSelectionRange(pos, pos);
        }
      });

      document.getElementById("histFilterBtn")?.addEventListener("click", openHistoryFilterSheet);
      document.getElementById("histClearBtn")?.addEventListener("click", () => {
        state.historyQuery = "";
        state.historyFilter = { type: "all", status: "all" };
        renderHistory();
      });

      document.getElementById("histDownloadStmtBtn")?.addEventListener("click", () => {
        const lines = [
          "EMBER BANK — ACCOUNT STATEMENT (DEMO)",
          `Customer: ${state.user.fullName}`,
          `Account:  ${state.user.accountName} ${maskAccount(state.user.accountNumber)}`,
          `Balance:  ${formatMoney(state.balance)}`,
          `Savings:  ${formatMoney(state.savingsBalance)}`,
          "------------------------------------------",
          ...filtered.map(
            (tx) => `${tx.date} | ${tx.ref} | ${tx.name} | ${formatSignedMoney(tx.amount, tx.direction)} | ${tx.status}`
          ),
        ].join("\n");
        const blob = new Blob([lines], { type: "text/plain;charset=utf-8" });
        const url = URL.createObjectURL(blob);
        const a = document.createElement("a");
        a.href = url;
        a.download = "EmberBank-Statement-Demo.txt";
        document.body.appendChild(a);
        a.click();
        a.remove();
        URL.revokeObjectURL(url);
        showToast("Statement downloaded");
      });

      els.screenMain.querySelectorAll("[data-hist-tx]").forEach((btn) => {
        btn.addEventListener("click", () => {
          state.activeTxId = btn.dataset.histTx;
          go("tx-detail");
        });
      });
    }

    function renderReceiptBodyHtml(tx) {
      return `
        <div class="receipt-head">
          <div class="receipt-mark">
            <img src="assets/ember-bank-logo.png" alt="Ember Bank" />
          </div>
          <div class="detail-main">
            <p class="detail-name">Ember Bank, ${
              tx.type === "transfer" ? "Transfer Receipt" : tx.type === "airtime" ? "Purchase Receipt" : "Payment Receipt"
            }</p>
            <p class="detail-sub tabular">${escapeHtml(tx.ref)} · ${escapeHtml(tx.date)}</p>
          </div>
        </div>

        <div class="summary-row"><span class="summary-label">${tx.direction === "in" ? "From" : "To"}</span><span class="summary-val">${escapeHtml(tx.name)}</span></div>
        ${tx.bank ? `<div class="summary-row"><span class="summary-label">Bank / Wallet</span><span class="summary-val">${escapeHtml(tx.bank)}</span></div>` : ""}
        ${tx.accountMasked ? `<div class="summary-row"><span class="summary-label">Account</span><span class="summary-val tabular">${escapeHtml(tx.accountMasked)}</span></div>` : ""}
        ${tx.categoryName ? `<div class="summary-row"><span class="summary-label">Category</span><span class="summary-val">${escapeHtml(tx.categoryName)}</span></div>` : ""}
        ${tx.customerRefLabel ? `<div class="summary-row"><span class="summary-label">${escapeHtml(tx.customerRefLabel)}</span><span class="summary-val tabular">${escapeHtml(tx.customerRefMasked)}</span></div>` : ""}
        ${tx.phoneMasked ? `<div class="summary-row"><span class="summary-label">Phone number</span><span class="summary-val tabular">${escapeHtml(tx.phoneMasked)}</span></div>` : ""}
        <div class="summary-row"><span class="summary-label">Account</span><span class="summary-val">${escapeHtml(state.user.accountName)} ${escapeHtml(maskAccount(state.user.accountNumber))}</span></div>
        <div class="summary-row"><span class="summary-label">Amount</span><span class="summary-val tabular">${escapeHtml(formatMoney(tx.amount))}</span></div>
        <div class="summary-row"><span class="summary-label">Fee</span><span class="summary-val tabular">${escapeHtml(formatMoney(tx.fee))}</span></div>
        <div class="summary-total-row">
          <span class="summary-total-label">Total</span>
          <span class="summary-total-val tabular">${escapeHtml(formatMoney(tx.total))}</span>
        </div>
        <p class="receipt-footnote">Authorised with PIN on the mobile app. Numbers are masked. Simulated, no real funds moved.</p>
      `;
    }

    function renderTxDetail() {
      const tx = state.transactions.find((t) => t.id === state.activeTxId);
      if (!tx) return go("history", { push: false });

      const statusNotice =
        tx.status === "Successful"
          ? `<div class="notice notice--success">${ICONS.tick}<span>This transaction is complete.</span></div>`
          : tx.status === "Pending"
          ? `<div class="notice notice--pending">${ICONS.clock}<span>Still checking with the provider. Do not repeat this transaction.</span></div>`
          : `<div class="notice notice--error">${ICONS.cross}<span>${tx.failedDeducted ? "Deducted and scheduled to return within 1 business day (sample)." : "Failed. No money was deducted from your account."}</span></div>`;

      els.screenMain.innerHTML = `
        <div class="stack">
          <div class="summary-card">
            ${renderReceiptBodyHtml(tx)}
          </div>
          ${statusNotice}
          <div class="stack-sm">
            ${tx.status === "Pending" ? `<button type="button" class="btn btn--primary" id="txRefreshBtn">Refresh status</button>` : ""}
            <button type="button" class="btn btn--secondary" id="txCopyRefBtn">${ICONS.copy}<span>Copy reference</span></button>
            <button type="button" class="btn btn--secondary" id="txViewReceiptBtn">View receipt</button>
            ${
              tx.status === "Successful" && tx.direction === "out"
                ? `<button type="button" class="btn btn--danger" id="txReportBtn">Report this transaction</button>`
                : tx.status === "Failed"
                ? `<button type="button" class="btn btn--secondary" id="txSupportBtn">Contact support</button>`
                : ""
            }
          </div>
        </div>
      `;

      document.getElementById("txRefreshBtn")?.addEventListener("click", () => {
        refreshPendingTransaction(tx, render);
      });
      document.getElementById("txCopyRefBtn")?.addEventListener("click", () => {
        if (navigator.clipboard?.writeText) navigator.clipboard.writeText(tx.ref).catch(() => {});
        showToast("Reference copied");
      });
      document.getElementById("txViewReceiptBtn")?.addEventListener("click", () => go("receipt"));
      document.getElementById("txReportBtn")?.addEventListener("click", () => {
        state.reportDraft = { txId: tx.id, reason: "", error: "" };
        go("report-tx");
      });
      document.getElementById("txSupportBtn")?.addEventListener("click", () => go("profile-help"));
    }

    function renderReceipt() {
      const tx = state.transactions.find((t) => t.id === state.activeTxId);
      if (!tx) return go("home", { push: false });

      els.screenMain.innerHTML = `
        <div class="stack-fill">
          <div class="summary-card">
            ${renderReceiptBodyHtml(tx)}
          </div>
          <div class="spacer"></div>
          <div class="stack-sm">
            <div class="btn-pair">
              <button type="button" class="btn btn--primary" id="rcptDownloadBtn">${ICONS.download}<span>Download</span></button>
              <button type="button" class="btn btn--secondary" id="rcptShareBtn">${ICONS.share}<span>Share</span></button>
            </div>
            <button type="button" class="btn btn--secondary" id="rcptHomeBtn">Back to home</button>
          </div>
        </div>
      `;

      document.getElementById("rcptDownloadBtn")?.addEventListener("click", () => {
        const text = [
          "EMBER BANK — SIMULATED RECEIPT",
          `Reference: ${tx.ref}`,
          `Date:      ${tx.date}`,
          `Counterparty: ${tx.name}`,
          `Account:   ${state.user.accountName} ${maskAccount(state.user.accountNumber)}`,
          `Amount:    ${formatMoney(tx.amount)}`,
          `Fee:       ${formatMoney(tx.fee)}`,
          `Total:     ${formatMoney(tx.total)}`,
          "Authorised with PIN on the mobile app. Numbers are masked. Simulated, no real funds moved.",
        ].join("\n");
        const blob = new Blob([text], { type: "text/plain;charset=utf-8" });
        const url = URL.createObjectURL(blob);
        const a = document.createElement("a");
        a.href = url;
        a.download = `${tx.ref}.txt`;
        document.body.appendChild(a);
        a.click();
        a.remove();
        URL.revokeObjectURL(url);
        showToast("Receipt downloaded");
      });

      document.getElementById("rcptShareBtn")?.addEventListener("click", () => {
        showToast("Receipt ready to share");
      });

      document.getElementById("rcptHomeBtn")?.addEventListener("click", () => {
        resetFlow();
        state.historyStack = [];
        go("home", { push: false });
      });
    }

    /* ----------------------------------------------------------------------
       Alerts & Reporting an Unfamiliar Debit
       ---------------------------------------------------------------------- */
    function renderAlerts() {
      const active = state.alerts.filter((a) => !a.resolved);
      els.screenMain.innerHTML = `
        <div class="stack">
          ${
            active.length
              ? `<div class="glass-panel">
                  ${active
                    .map(
                      (a) => `
                      <button type="button" class="alert-row" data-al-id="${a.id}">
                        <span class="alert-icon ${a.kind === "unfamiliar" ? "alert-icon--danger" : "alert-icon--pending"}">
                          ${a.kind === "unfamiliar" ? ICONS.warn : ICONS.clock}
                        </span>
                        <div class="alert-copy">
                          <p class="alert-title">${escapeHtml(a.title)}</p>
                          <p class="alert-sub">${escapeHtml(a.subtitle)}</p>
                        </div>
                        ${ICONS.chevron}
                      </button>
                    `
                    )
                    .join("")}
                </div>`
              : `<div class="solid-card solid-card--pad center-state">
                  <p class="section-title">No active alerts</p>
                  <p class="caption">All account notices have been reviewed.</p>
                </div>`
          }
        </div>
      `;

      els.screenMain.querySelectorAll("[data-al-id]").forEach((btn) => {
        btn.addEventListener("click", () => {
          const alert = state.alerts.find((a) => a.id === btn.dataset.alId);
          if (!alert) return;
          if (alert.kind === "pending") {
            state.activeTxId = alert.txId;
            go("tx-detail");
          } else {
            state.activeAlertId = alert.id;
            go("alert-detail");
          }
        });
      });
    }

    function renderAlertDetail() {
      const alert = state.alerts.find((a) => a.id === state.activeAlertId);
      const tx = alert ? state.transactions.find((t) => t.id === alert.txId) : null;
      if (!alert || !tx) return go("home", { push: false });

      els.screenMain.innerHTML = `
        <div class="stack-fill">
          <div class="glass-panel" style="padding:16px;">
            <div class="stack-sm">
              <div style="display:flex; align-items:center; gap:10px;">
                <span class="alert-icon alert-icon--danger">${ICONS.warn}</span>
                <div>
                  <h2 class="section-title">Is this debit yours?</h2>
                  <p class="caption">${escapeHtml(tx.name)} · ${escapeHtml(formatMoney(tx.amount))}</p>
                </div>
              </div>
              <p class="caption">${escapeHtml(tx.date)} · Reference ${escapeHtml(tx.ref)}</p>
            </div>
          </div>

          <div class="spacer"></div>
          <div class="stack-sm">
            <button type="button" class="btn btn--secondary" id="alViewTxBtn">View transaction details</button>
            <button type="button" class="btn btn--danger" id="alReportBtn">Report this transaction</button>
            <button type="button" class="btn btn--secondary" id="alRecogniseBtn">I recognise this</button>
          </div>
        </div>
      `;

      document.getElementById("alViewTxBtn")?.addEventListener("click", () => {
        state.activeTxId = tx.id;
        go("tx-detail");
      });
      document.getElementById("alReportBtn")?.addEventListener("click", () => {
        state.reportDraft = { txId: tx.id, reason: "", error: "" };
        go("report-tx");
      });
      document.getElementById("alRecogniseBtn")?.addEventListener("click", () => {
        alert.resolved = true;
        showToast("Alert dismissed");
        state.historyStack = [];
        go("home", { push: false });
      });
    }

    function renderReportTx() {
      const d = state.reportDraft;
      const tx = state.transactions.find((t) => t.id === d.txId);

      els.screenMain.innerHTML = `
        <div class="stack-fill">
          ${
            tx
              ? `<div class="summary-card">
                  <div class="summary-row"><span class="summary-label">Transaction</span><span class="summary-val">${escapeHtml(tx.name)}</span></div>
                  <div class="summary-row"><span class="summary-label">Amount</span><span class="summary-val tabular">${escapeHtml(formatMoney(tx.amount))}</span></div>
                </div>`
              : ""
          }

          ${d.error ? `<div class="notice notice--error" role="alert">${ICONS.warn}<span>${escapeHtml(d.error)}</span></div>` : ""}

          <div class="solid-card" role="radiogroup" aria-label="Reason for report">
            ${REPORT_REASONS.map(
              (r) => `
                <button type="button" class="reason-option" role="radio" aria-checked="${d.reason === r}" data-reason="${escapeHtml(r)}">
                  <span class="radio-ring" aria-hidden="true"></span>
                  <span>${escapeHtml(r)}</span>
                </button>
              `
            ).join("")}
          </div>

          <div class="spacer"></div>
          <button type="button" class="btn btn--primary" id="reportSendBtn">Send report</button>
        </div>
      `;

      els.screenMain.querySelectorAll("[data-reason]").forEach((btn) => {
        btn.addEventListener("click", () => {
          d.reason = btn.dataset.reason;
          d.error = "";
          renderReportTx();
        });
      });

      document.getElementById("reportSendBtn")?.addEventListener("click", () => {
        if (!d.reason) {
          d.error = "Tell us what happened so we know how to help.";
          renderReportTx();
          return;
        }
        const req = {
          id: `req-${Date.now()}`,
          ref: generateRef("NB-RPT"),
          title: tx ? `${tx.name} (${formatMoney(tx.amount)})` : "Account issue",
          reason: d.reason,
          date: "Today, 09:42",
          step: 2,
        };
        state.requests.unshift(req);
        state.activeRequestId = req.id;

        const linkedAlert = state.alerts.find((a) => a.txId === d.txId);
        if (linkedAlert) linkedAlert.resolved = true;

        go("report-received", { push: false });
      });
    }

    function renderReportReceived() {
      const req = state.requests.find((r) => r.id === state.activeRequestId);
      if (!req) return go("home", { push: false });

      els.screenMain.innerHTML = `
        <div class="stack-fill">
          <div class="center-state">
            <div class="state-circle state-circle--success">${ICONS.tick}</div>
            <h2 class="welcome-title" style="font-size:1.35em;">Report received</h2>
            <p class="caption">Our team will review your report and keep you updated.</p>
          </div>

          <div class="summary-card">
            <div class="summary-row"><span class="summary-label">Reference</span><span class="summary-val tabular">${escapeHtml(req.ref)}</span></div>
            <div class="summary-row"><span class="summary-label">Reason</span><span class="summary-val">${escapeHtml(req.reason)}</span></div>
          </div>

          <div class="spacer"></div>
          <div class="stack-sm">
            <button type="button" class="btn btn--primary" id="rrTrackBtn">Track request status</button>
            <button type="button" class="btn btn--secondary" id="rrHomeBtn">Back to home</button>
          </div>
        </div>
      `;

      document.getElementById("rrTrackBtn")?.addEventListener("click", () => go("request-status"));
      document.getElementById("rrHomeBtn")?.addEventListener("click", () => {
        state.historyStack = [];
        go("home", { push: false });
      });
    }

    function renderRequestStatus() {
      const req = state.requests.find((r) => r.id === state.activeRequestId) || state.requests[0];
      if (!req) return go("profile-help", { push: false });

      const steps = [
        { num: 1, title: "Received", desc: "We logged your report and assigned a reference." },
        { num: 2, title: "Under review", desc: "A specialist is checking the transaction record." },
        { num: 3, title: "Resolved", desc: "Outcome and refund status will be confirmed." },
      ];

      els.screenMain.innerHTML = `
        <div class="stack">
          <div class="summary-card">
            <div class="summary-row"><span class="summary-label">Reference</span><span class="summary-val tabular">${escapeHtml(req.ref)}</span></div>
            <div class="summary-row"><span class="summary-label">Subject</span><span class="summary-val">${escapeHtml(req.title)}</span></div>
            <div class="summary-row"><span class="summary-label">Reason</span><span class="summary-val">${escapeHtml(req.reason)}</span></div>
          </div>

          <div class="solid-card solid-card--pad">
            <ul class="timeline">
              ${steps
                .map((s) => {
                  const done = s.num < req.step;
                  const active = s.num === req.step;
                  const dotCls = done ? "tl-dot--done" : active ? "tl-dot--active" : "";
                  return `
                    <li>
                      <span class="tl-dot ${dotCls}">${done ? ICONS.tick : active ? ICONS.clock : ""}</span>
                      <div>
                        <strong style="display:block; font-size:0.95em;">${s.title}</strong>
                        <span class="caption">${s.desc}</span>
                      </div>
                    </li>
                  `;
                })
                .join("")}
            </ul>
          </div>
        </div>
      `;
    }

    /* ----------------------------------------------------------------------
       Profile & Sub-screens
       ---------------------------------------------------------------------- */
    function renderProfile() {
      els.screenMain.innerHTML = `
        <div class="stack">
          <div class="solid-card solid-card--pad" style="display:flex; align-items:center; gap:12px;">
            <span class="avatar-circle" style="width:48px; height:48px; font-size:1em;">${escapeHtml(initialsOf(state.user.fullName))}</span>
            <div>
              <h2 class="section-title" style="font-size:1.08em;">${escapeHtml(state.user.fullName)}</h2>
              <p class="caption tabular">${escapeHtml(state.user.accountName)} ${escapeHtml(maskAccount(state.user.accountNumber))}</p>
            </div>
          </div>

          <div class="solid-card">
            <button type="button" class="detail-row" data-prof-go="profile-info">
              <div class="detail-main"><p class="detail-name">Your information</p><p class="detail-sub">Name, contact and account number</p></div>
              ${ICONS.chevron}
            </button>
            <button type="button" class="detail-row" id="profCardSheetBtn">
              <div class="detail-main"><p class="detail-name">Virtual card & limits</p><p class="detail-sub">${state.card.frozen ? "Frozen" : "Active"} · ${formatMoney(state.card.dailyLimit)}/day</p></div>
              ${ICONS.chevron}
            </button>
            <button type="button" class="detail-row" data-prof-go="profile-settings">
              <div class="detail-main"><p class="detail-name">Settings</p><p class="detail-sub">Privacy, alerts and PIN</p></div>
              ${ICONS.chevron}
            </button>
            <button type="button" class="detail-row" data-prof-go="profile-display">
              <div class="detail-main"><p class="detail-name">Display and text</p><p class="detail-sub">Light or dark mode, text size, glass</p></div>
              ${ICONS.chevron}
            </button>
            <button type="button" class="detail-row" data-prof-go="profile-help">
              <div class="detail-main"><p class="detail-name">Help centre</p><p class="detail-sub">Questions, report a problem, requests</p></div>
              ${ICONS.chevron}
            </button>
            <button type="button" class="detail-row" id="profInstallBtn">
              <div class="detail-main"><p class="detail-name">Install Ember Bank app</p><p class="detail-sub">Add temporary standalone app for class demo</p></div>
              ${ICONS.chevron}
            </button>
          </div>

          <button type="button" class="btn btn--danger" id="profileSignoutBtn">Sign out</button>
        </div>
      `;

      els.screenMain.querySelectorAll("[data-prof-go]").forEach((btn) => {
        btn.addEventListener("click", () => go(btn.dataset.profGo));
      });
      document.getElementById("profCardSheetBtn")?.addEventListener("click", openCardControlsSheet);
      document.getElementById("profInstallBtn")?.addEventListener("click", triggerInstallFlow);

      document.getElementById("profileSignoutBtn")?.addEventListener("click", () => {
        openDialog({
          title: "Sign out of Ember Bank?",
          desc: "You will return to the welcome screen.",
          buttons: [
            {
              label: "Sign out",
              cls: "btn--danger",
              onClick: () => {
                state.signedIn = false;
                state.historyStack = [];
                state.welcomeAnimate = true;
                clearRevealTimer();
                showToast("You have signed out");
                go("welcome", { push: false });
              },
            },
            { label: "Cancel", cls: "btn--secondary" },
          ],
        });
      });
    }

    function renderProfileInfo() {
      const shownNum = state.profileRevealed
        ? state.user.accountNumber
        : maskAccount(state.user.accountNumber);

      els.screenMain.innerHTML = `
        <div class="stack">
          <div class="summary-card">
            <div class="summary-row"><span class="summary-label">Name</span><span class="summary-val">${escapeHtml(state.user.fullName)}</span></div>
            <div class="summary-row"><span class="summary-label">Mobile</span><span class="summary-val tabular">${escapeHtml(state.user.mobile)}</span></div>
            <div class="summary-row"><span class="summary-label">Email</span><span class="summary-val">${escapeHtml(state.user.email)}</span></div>
            <div class="summary-row"><span class="summary-label">Account</span><span class="summary-val">${escapeHtml(state.user.accountName)}</span></div>
            <div class="summary-row"><span class="summary-label">Account number</span><span class="summary-val tabular">${escapeHtml(shownNum)}</span></div>
          </div>

          <button type="button" class="btn btn--secondary" id="profRevealBtn">
            ${state.profileRevealed ? ICONS.eyeOff : ICONS.eye}
            <span>${state.profileRevealed ? "Hide account number" : "Reveal account number"}</span>
          </button>
        </div>
      `;

      document.getElementById("profRevealBtn")?.addEventListener("click", () => {
        if (state.profileRevealed) {
          clearRevealTimer();
          renderProfileInfo();
          return;
        }
        clearRevealTimer();
        state.profileRevealed = true;
        renderProfileInfo();
        revealTimer = setTimeout(() => {
          state.profileRevealed = false;
          if (state.screen === "profile-info") renderProfileInfo();
        }, 8000);
      });
    }

    function renderProfileSettings() {
      const cp = state.changePin;
      const cpActive = cp.step === "current" ? cp.current : cp.step === "new1" ? cp.new1 : cp.new2;
      const cpLabel =
        cp.step === "current"
          ? "Current 4-digit PIN"
          : cp.step === "new1"
          ? "New 4-digit PIN"
          : "Re-enter new PIN";

      els.screenMain.innerHTML = `
        <div class="stack">
          <div class="solid-card">
            ${renderSwitchRow({
              id: "swHideSigninBtn",
              title: "Hide balance on sign-in",
              sub: "Masks your balance until you tap Show",
              checked: state.hideBalanceOnSignin,
            })}
            ${renderSwitchRow({
              id: "swAlertsBtn",
              title: "Alerts",
              sub: "Show account alerts on Home",
              checked: state.alertsEnabled,
            })}
            ${renderSwitchRow({
              id: "swRoundUpBtn",
              title: "Auto-save round-ups",
              sub: "Move GH₵ 2.00 to Savings Vault on outgoing payments",
              checked: state.autoSaveRoundUp,
            })}
          </div>

          <div class="solid-card solid-card--pad stack">
            <h2 class="section-title">Change PIN</h2>
            ${cp.error ? `<div class="notice notice--error" role="alert">${ICONS.warn}<span>${escapeHtml(cp.error)}</span></div>` : ""}
            <span class="caption">${cpLabel}</span>
            ${renderPinDotsHtml(cpActive.length)}
            ${renderKeypadHtml()}
            <button type="button" class="btn btn--primary" id="cpNextBtn" ${cpActive.length === 4 ? "" : "disabled"}>
              ${cp.step === "new2" ? "Update PIN" : "Continue"}
            </button>
          </div>
        </div>
      `;

      document.getElementById("swHideSigninBtn")?.addEventListener("click", () => {
        state.hideBalanceOnSignin = !state.hideBalanceOnSignin;
        renderProfileSettings();
      });
      document.getElementById("swAlertsBtn")?.addEventListener("click", () => {
        state.alertsEnabled = !state.alertsEnabled;
        renderProfileSettings();
      });
      document.getElementById("swRoundUpBtn")?.addEventListener("click", () => {
        state.autoSaveRoundUp = !state.autoSaveRoundUp;
        renderProfileSettings();
      });

      bindKeypad((k) => {
        cp.error = "";
        const prop = cp.step === "current" ? "current" : cp.step === "new1" ? "new1" : "new2";
        if (k === "backspace") cp[prop] = cp[prop].slice(0, -1);
        else if (cp[prop].length < 4 && /^\d$/.test(k)) cp[prop] += k;
        renderProfileSettings();
      });

      document.getElementById("cpNextBtn")?.addEventListener("click", () => {
        if (cp.step === "current") {
          if (cp.current !== state.user.pin) {
            cp.current = "";
            cp.error = "That PIN is not right.";
            renderProfileSettings();
            return;
          }
          cp.step = "new1";
          renderProfileSettings();
        } else if (cp.step === "new1") {
          cp.step = "new2";
          renderProfileSettings();
        } else {
          if (cp.new1 !== cp.new2) {
            cp.new1 = "";
            cp.new2 = "";
            cp.step = "new1";
            cp.error = "The two PINs did not match. Choose your PIN again.";
            renderProfileSettings();
            return;
          }
          state.user.pin = cp.new1;
          state.changePin = { step: "current", current: "", new1: "", new2: "", error: "" };
          syncThemeAndDisplayAttrs();
          showToast("PIN updated");
          renderProfileSettings();
        }
      });
    }

    function renderProfileDisplay() {
      const scales = [
        { val: "1", label: "Standard (100%)" },
        { val: "1.15", label: "Large (115%)" },
        { val: "1.3", label: "Extra large (130%)" },
      ];

      els.screenMain.innerHTML = `
        <div class="stack">
          <div class="solid-card">
            ${renderSwitchRow({
              id: "dispDarkBtn",
              title: "Dark mode",
              sub: "Warm dark surfaces with high contrast",
              checked: state.theme === "dark",
            })}
            ${renderSwitchRow({
              id: "dispReduceTransBtn",
              title: "Reduce transparency",
              sub: "Replaces glass surfaces with solid colour",
              checked: state.reduceTransparency,
            })}
            ${renderSwitchRow({
              id: "dispReduceMotionBtn",
              title: "Reduce motion",
              sub: "Stops the welcome logo slide and transitions",
              checked: state.reduceMotion,
            })}
          </div>

          <div class="solid-card solid-card--pad stack">
            <span class="field-label">Text size</span>
            <div class="chip-row">
              ${scales
                .map(
                  (s) =>
                    `<button type="button" class="chip" data-text-scale="${s.val}" aria-pressed="${state.textScale === s.val}">${s.label}</button>`
                )
                .join("")}
            </div>
            <div class="glass-panel" style="padding:12px 14px;">
              <strong style="display:block;">Preview text</strong>
              <span class="caption">Available Balance GH₵ 4,827.50 · Every fee shown before you pay.</span>
            </div>
          </div>
        </div>
      `;

      document.getElementById("dispDarkBtn")?.addEventListener("click", () => {
        state.theme = state.theme === "dark" ? "light" : "dark";
        syncThemeAndDisplayAttrs();
        renderProfileDisplay();
      });
      document.getElementById("dispReduceTransBtn")?.addEventListener("click", () => {
        state.reduceTransparency = !state.reduceTransparency;
        syncThemeAndDisplayAttrs();
        renderProfileDisplay();
      });
      document.getElementById("dispReduceMotionBtn")?.addEventListener("click", () => {
        state.reduceMotion = !state.reduceMotion;
        syncThemeAndDisplayAttrs();
        renderProfileDisplay();
      });
      els.screenMain.querySelectorAll("[data-text-scale]").forEach((btn) => {
        btn.addEventListener("click", () => {
          state.textScale = btn.dataset.textScale;
          syncThemeAndDisplayAttrs();
          renderProfileDisplay();
        });
      });
    }

    function renderProfileHelp() {
      els.screenMain.innerHTML = `
        <div class="stack">
          <div class="solid-card">
            <details class="faq-item">
              <summary class="faq-summary">How do I test transfers and bills in this demo?</summary>
              <div class="faq-body">
                PIN is <strong>1234</strong> and recovery code is <strong>482913</strong>. Valid bank accounts: 1000200030, 2000300040, 3000400050. Meter refs: 0542871934, 0245550101, 0207770202.
              </div>
            </details>
            <details class="faq-item">
              <summary class="faq-summary">Why did a bill payment show Pending or Failed?</summary>
              <div class="faq-body">
                City Water Services demonstrates a safe Pending check (tap Refresh status twice to confirm), and FibreNet Services demonstrates a safe Failed payment with no money deducted.
              </div>
            </details>
            <details class="faq-item">
              <summary class="faq-summary">How are fees calculated?</summary>
              <div class="faq-body">
                Transfers cost GH₵ 1.00 up to GH₵ 500 and GH₵ 2.50 above. Bills cost GH₵ 2.00. Airtime & data bundles are free.
              </div>
            </details>
          </div>

          <button type="button" class="btn btn--secondary" id="helpReportProblemBtn">Report a problem</button>

          <section class="stack-sm">
            <h2 class="section-title">Support requests</h2>
            <div class="solid-card">
              ${
                state.requests.length
                  ? state.requests
                      .map(
                        (r) => `
                      <button type="button" class="detail-row" data-req-id="${r.id}">
                        <div class="detail-main">
                          <p class="detail-name tabular">${escapeHtml(r.ref)}</p>
                          <p class="detail-sub">${escapeHtml(r.title)} · ${escapeHtml(r.reason)}</p>
                        </div>
                        ${ICONS.chevron}
                      </button>
                    `
                      )
                      .join("")
                  : `<div style="padding:14px;" class="caption">No support requests yet.</div>`
              }
            </div>
          </section>
        </div>
      `;

      document.getElementById("helpReportProblemBtn")?.addEventListener("click", () => {
        state.reportDraft = { txId: null, reason: "", error: "" };
        go("report-tx");
      });

      els.screenMain.querySelectorAll("[data-req-id]").forEach((btn) => {
        btn.addEventListener("click", () => {
          state.activeRequestId = btn.dataset.reqId;
          go("request-status");
        });
      });
    }

    /* ----------------------------------------------------------------------
       Main Render Orchestrator
       ---------------------------------------------------------------------- */
    function render() {
      syncThemeAndDisplayAttrs();

      const s = state.screen;
      const showHeader = s !== "welcome" && s !== "home" && s !== "processing";
      const showBottomNav = state.signedIn && TAB_SCREENS.has(s);
      const TOP_LEVEL_TABS = new Set(["transfers", "history", "profile"]);

      els.statusBar.classList.toggle("status-bar--welcome", s === "welcome");
      els.screenMain.classList.toggle("screen-main--welcome", s === "welcome");

      els.topHeader.hidden = !showHeader;
      els.bottomNav.hidden = !showBottomNav;

      if (showHeader) {
        const cfg = getHeaderConfig(s);
        els.headerBackBtn.hidden = TOP_LEVEL_TABS.has(s);
        els.headerTitle.textContent = cfg.title;
        els.headerSubtitle.textContent = cfg.subtitle || "";
        els.headerSubtitle.hidden = !cfg.subtitle;
        els.headerRight.innerHTML = cfg.rightHtml || "";
      }

      if (showBottomNav) {
        const activeTab = activeTabForScreen(s);
        els.bottomNav.querySelectorAll(".tab-btn").forEach((btn) => {
          if (btn.dataset.tab === activeTab) btn.setAttribute("aria-current", "page");
          else btn.removeAttribute("aria-current");
        });
      }

      renderToast();

      switch (s) {
        case "welcome":
          renderWelcome();
          break;
        case "signin":
          renderSignin();
          break;
        case "signin-paused":
          renderSigninPaused();
          break;
        case "create-account":
          renderCreateAccount();
          break;
        case "reset-pin":
          renderResetPin();
          break;
        case "home":
          renderHome();
          break;
        case "receive":
          renderReceive();
          break;
        case "transfers":
          renderTransfers();
          break;
        case "send-recipient":
          renderSendRecipient();
          break;
        case "choose-bank":
          renderChooseBank();
          break;
        case "send-check":
          renderSendCheck();
          break;
        case "send-amount":
          renderSendAmount();
          break;
        case "send-review":
          renderSendReview();
          break;
        case "bills-category":
          renderBillsCategory();
          break;
        case "bills-provider":
          renderBillsProvider();
          break;
        case "bills-details":
          renderBillsDetails();
          break;
        case "bills-amount":
          renderBillsAmount();
          break;
        case "bills-review":
          renderBillsReview();
          break;
        case "airtime-details":
          renderAirtimeDetails();
          break;
        case "airtime-review":
          renderAirtimeReview();
          break;
        case "confirm-pin":
          renderConfirmPin();
          break;
        case "processing":
          renderProcessing();
          break;
        case "result":
          renderResult();
          break;
        case "history":
          renderHistory();
          break;
        case "tx-detail":
          renderTxDetail();
          break;
        case "receipt":
          renderReceipt();
          break;
        case "alerts":
          renderAlerts();
          break;
        case "alert-detail":
          renderAlertDetail();
          break;
        case "report-tx":
          renderReportTx();
          break;
        case "report-received":
          renderReportReceived();
          break;
        case "request-status":
          renderRequestStatus();
          break;
        case "profile":
          renderProfile();
          break;
        case "profile-info":
          renderProfileInfo();
          break;
        case "profile-settings":
          renderProfileSettings();
          break;
        case "profile-display":
          renderProfileDisplay();
          break;
        case "profile-help":
          renderProfileHelp();
          break;
        default:
          renderWelcome();
      }
    }

    /* ----------------------------------------------------------------------
       Global Shell Event Listeners
       ---------------------------------------------------------------------- */
    els.headerBackBtn.addEventListener("click", goBack);
    els.statusDemoBtn?.addEventListener("click", openDemoControlsSheet);

    els.bottomNav.querySelectorAll(".tab-btn").forEach((btn) => {
      btn.addEventListener("click", () => {
        state.historyStack = [];
        go(btn.dataset.tab, { push: false });
      });
    });

    els.sheetCloseBtn.addEventListener("click", closeSheet);
    els.sheetBackdrop.addEventListener("click", (e) => {
      if (e.target === els.sheetBackdrop) closeSheet();
    });
    els.dialogBackdrop.addEventListener("click", (e) => {
      if (e.target === els.dialogBackdrop) closeDialog();
    });

    document.addEventListener("keydown", (e) => {
      if (e.key === "Escape") {
        if (!els.dialogBackdrop.hidden) closeDialog();
        else if (!els.sheetBackdrop.hidden) closeSheet();
      }
    });

    document.addEventListener("visibilitychange", () => {
      if (document.hidden && state.signedIn && !state.balanceHidden) {
        state.balanceHidden = true;
        if (state.screen === "home") renderHome();
      }
    });

    els.demoThemeToggle?.addEventListener("click", () => {
      state.theme = state.theme === "dark" ? "light" : "dark";
      render();
    });

    els.demoOutcomeSelect?.addEventListener("change", (e) => {
      state.simulatorOutcome = e.target.value;
    });

    els.demoBgBtn?.addEventListener("click", () => {
      if (!state.signedIn) {
        showToast("Sign in first to test background auto-hide");
        return;
      }
      state.balanceHidden = true;
      announce("Balance hidden");
      showToast("App returned from background — balance hidden");
      if (state.screen === "home") renderHome();
    });

    els.demoMotionToggle?.addEventListener("click", () => {
      state.reduceMotion = !state.reduceMotion;
      syncThemeAndDisplayAttrs();
      if (state.screen === "profile-display") renderProfileDisplay();
    });

    els.demoResetBtn?.addEventListener("click", () => {
      clearRevealTimer();
      clearProcessingTimers();
      state = createInitialState();
      showToast("Prototype reset");
      render();
    });

    els.installAppBtn?.addEventListener("click", triggerInstallFlow);

    render();
  }

  /* ------------------------------------------------------------------------
     Exports for Automated Node Tests
     ------------------------------------------------------------------------ */
  const exported = {
    DEMO_PIN,
    RECOVERY_CODE,
    OPENING_BALANCE,
    OPENING_SAVINGS,
    maskAccount,
    getFirstName,
    formatMoney,
    formatSignedMoney,
    calculateFee,
    calculateLoanQuote,
    lookupRecipient,
    lookupCustomerRef,
    resolveAutomaticOutcome,
    validateTransferAmount,
    validateBillAmount,
    validateAirtimeInput,
    filterHistoryTransactions,
    createInitialTransactions,
  };

  if (typeof module !== "undefined" && module.exports) {
    module.exports = exported;
  } else if (root) {
    root.EmberBankDemo = exported;
  }
})(typeof window !== "undefined" ? window : globalThis);
