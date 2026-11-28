# Ceylon Shield (`Ceylon_Sheild`) — Project Specification

## 1. Project Overview
* **Event:** MLH – Campus Hack Days (SEUSL) 2026
* **Problem Statement:** 05 – Protecting People from Online Scams
* **Goal:** A privacy-first, real-time Android scam protection app tailored for Sri Lanka (English, Sinhala, Tamil, and Singlish). It intercepts incoming SMS/WhatsApp notifications, filters & redacts sensitive personal data on-device, runs hybrid URL forensics + Gemini 2.5 Flash multimodal analysis, and provides instant risk alerts with one-tap emergency actions.

---

## 2. Repository Structure & Agent Boundaries
```text
Ceylon_Sheild/
├── server/          # Member A ONLY — Node.js + Express + Gemini 2.5  Flash API
├── client/          # Member B ONLY — Flutter Android App
├── PROJECT_SPEC.md  # Shared source of truth (DO NOT delete)
├── .gitignore
└── README.md