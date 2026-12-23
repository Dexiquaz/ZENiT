CREATE TABLE habits(
        id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, description TEXT,
        recurrence INTEGER, category TEXT, reminder_enabled INTEGER DEFAULT 0,
        reminder_hour INTEGER, reminder_minute INTEGER, reminder_weekday INTEGER,
        reminder_day_of_month INTEGER, created_at TEXT, completion_dates TEXT
      );
CREATE TABLE projects(
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT
      );
CREATE TABLE tasks(
        id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, project_id INTEGER,
        parent_id INTEGER, priority INTEGER, due_date TEXT, reminder_at TEXT,
        is_pinned INTEGER DEFAULT 0, completed INTEGER,
        created_at TEXT, FOREIGN KEY(project_id) REFERENCES projects(id)
      );
CREATE TABLE focus_sessions(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id INTEGER,
        task_title_snapshot TEXT,
        status INTEGER NOT NULL,
        phase INTEGER NOT NULL,
        focus_duration_seconds INTEGER NOT NULL,
        break_duration_seconds INTEGER NOT NULL,
        remaining_seconds INTEGER NOT NULL,
        completed_focus_sessions INTEGER NOT NULL DEFAULT 0,
        started_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        completed_at TEXT,
        FOREIGN KEY(task_id) REFERENCES tasks(id)
      );
CREATE TABLE journal_entries(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      timestamp TEXT NOT NULL,
      title TEXT,
      content TEXT,
      mood TEXT
    );
INSERT INTO projects VALUES (1,'PERSONAL');
INSERT INTO tasks VALUES (2,'Read',1,NULL,0,'2026-01-05T18:00:00',NULL,0,1,'2026-01-04T09:00:00');
INSERT INTO habits VALUES (3,'Walk','',0,'Health',1,9,30,NULL,NULL,'2026-01-01T09:00:00','["2026-01-04T09:00:00","2026-01-05T09:00:00"]');
INSERT INTO focus_sessions VALUES (4,2,'Read',0,0,1500,300,900,0,'2026-01-05T10:00:00','2026-01-05T10:10:00',NULL);
INSERT INTO journal_entries VALUES (5,'2026-01-05T09:30:00','Daily reflection','Keep this ordinary entry','🙂');
INSERT INTO journal_entries VALUES (6,'2026-01-05T18:30:00','','Second entry',NULL);
