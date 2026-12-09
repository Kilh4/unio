# ADR 0005 — Lecturer directory, community feed and campus market

* Status: Accepted (2026-12-09, requested by the user)

## Context
Students asked for three shared features on top of the course libraries (ADR 0004):
a directory of lecturers (official email, office, office hours) with ratings, a place to post
short notices, and «حراج الجامعة», a marketplace for used books, notes, tools and lab coats.

## Decision
* Reuse the Supabase project and identity from ADR 0004. No new backend, no new SDK.
* **Lecturers** are crowd-sourced. Any signed-in student can add or correct an entry.
  Only official contact details are asked for; the form says not to add personal mobiles.
* **Ratings** use three 1–5 axes chosen by the user: الشرح (explanation), الدرجات (grading),
  الأسلوب (manner). One rating per student per lecturer (upsert). Raw rows are readable only by their
  author; everyone else sees averages and comments through `SECURITY DEFINER` RPCs that return no user ids.
* **Community posts** are anonymous to other students, up to 1000 characters, optionally tagged with a
  course. Three reports from different users hide a post (trigger in schema `private`).
* **Campus market**: listings with title, price (0 = free), category, condition, optional course,
  seller-chosen contact and up to four photos. The app never handles payments; buyers contact the
  seller (WhatsApp link when the contact is a Saudi mobile). Photos are downscaled to 1600 px and
  re-encoded on device, which strips EXIF/GPS, then stored in private bucket `market` under the
  seller's own folder. Sellers may edit their listing but column grants stop them changing
  `is_hidden` or `reports_count`. Three reports hide a listing.

## Consequences
* Moderation is community-driven (reports). An admin view is future work.
* Lecturer data can be wrong; anyone can correct it, and `updated_by` records who did.
* The client code is split per feature: `SupabaseCommunity.swift`, `SupabaseMarket.swift`,
  and in the app `LecturersView`, `CommunityView`, `MarketView` with their view models.
