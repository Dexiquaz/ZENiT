# ZENiT - Final Codebase Analysis Summary

## Project Overview

**ZENiT** is an offline-first personal productivity Flutter application with no account requirement and all data stored locally on the user's device.

| Package Name | zenit |
| Version | 1.3.0+2 |
| Framework | Flutter with Riverpod |
| Navigation | GoRouter |
| Storage | SQLCipher (encrypted SQLite) |

---
## Data Models (All use _unset sentinel value)

| Task | id, title, projectId, parentId, priority, dueDate, reminderAt, pinned, completed, createdAt | Supports task nesting, reminders, and project linking |

---
## Core Providers (Riverpod-based)
