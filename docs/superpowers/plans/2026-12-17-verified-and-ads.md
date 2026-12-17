# Verified badges, category firm ads, Home banners — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Verified users and firms, firm ads first in their category, Home banners, one-row Home categories.

**Architecture:** Additive API fields (`verified`, `advertised`) and ordering in `Api::V1::FirmsController#index`; dashboard member actions `toggle_verified`; Android reads the fields and calls `GET home_banners`.

**Tech Stack:** Rails 8.1 / RSpec; Kotlin / Compose / JUnit 4.

**Spec:** `docs/superpowers/specs/2026-12-17-verified-and-ads-design.md`

## Global Constraints

- Verified changes are super-admin only (Admin::BaseController default for writes).
- Every API change is additive; old apps keep working.
- Banner destination formats: blank, `https?://…`, `firm:ID`, `article:ID`, `listing:ID`, `category:ID`.

## Review Focus

- A category list with an explicit `f[s]` sort keeps that sort (no ads first).
- An ad on a hidden firm, or an inactive ad, never moves a firm up or tags it.
- Page 2 of a category list does not repeat an advertised firm.
- A banner with an unknown destination saved before validation existed still lists in the API.
- The Home carousel with one banner does not auto-slide or show dots.

---

### Task 1 (backend): verified firms + one-click toggles
Migration `add_column :firms, :verified, :boolean, default: false, null: false`; `Firm` ransack admin tier + `verified`; `SUPER_ADMIN_ONLY` + `:verified`; form checkbox, list badge + filter, show-page button; `patch :toggle_verified` on admin users and firms; serializers. Specs: request specs for toggles (super admin flips, admin refused), API `verified` on firms and firm ads.

### Task 2 (backend): category ads first
In `FirmsController#index`, when narrowed to categories and no `f[s]`: left join active ads, order by ad presence, ad position, then name, id; `advertised_ids` to FirmSerializer (`advertised:`). Specs: ads first, inactive ignored, explicit sort wins, no ad flag outside categories, paging.

### Task 3 (backend): banners and texts
`HomeBanner` destination validation; form hint; rename banner texts; firm-ads screens in Egyptian Arabic. Specs: destination validation.

### Task 4 (android): verified icons, banners, category ads, one-row categories
`VerifiedIcon(tint)`; `FirmDto.verified`, `FirmDto.advertised`; `HomeBannerDto` + `AghourApi.homeBanners()`; `bannerTarget(destination)` pure parser (tested); Home carousel; «إعلان» tag on advertised rows; one-row categories. Verify with `./gradlew assembleDebug testDebugUnitTest lintDebug`.
