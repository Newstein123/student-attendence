-- AttendEase - database schema (MySQL / TiDB)
--
-- 1) Create the database once (in DBeaver), then select it:
--      CREATE DATABASE IF NOT EXISTS attendease;
--      USE attendease;
-- 2) Run this file, then run seed.sql.
--
-- WARNING: the DROP statements delete existing data.
-- Order matters: attendance references students and teachers, so drop it first.

DROP TABLE IF EXISTS attendance;
DROP TABLE IF EXISTS students;
DROP TABLE IF EXISTS teachers;

CREATE TABLE teachers (
  id            INT AUTO_INCREMENT PRIMARY KEY,
  name          VARCHAR(100) NOT NULL,
  email         VARCHAR(150) NOT NULL UNIQUE,
  password_hash VARCHAR(255) NOT NULL,
  created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE students (
  id          INT AUTO_INCREMENT PRIMARY KEY,
  student_no  VARCHAR(20)  NOT NULL UNIQUE,
  full_name   VARCHAR(100) NOT NULL,
  email       VARCHAR(150) NULL,
  class_name  VARCHAR(50)  NOT NULL,
  created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

CREATE TABLE attendance (
  id              INT AUTO_INCREMENT PRIMARY KEY,
  student_id      INT  NOT NULL,
  teacher_id      INT  NOT NULL,
  attendance_date DATE NOT NULL,
  status          ENUM('present','absent','late') NOT NULL,
  remarks         VARCHAR(255) NULL,
  created_at      TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at      TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uq_student_date (student_id, attendance_date),
  INDEX idx_date (attendance_date),
  FOREIGN KEY (student_id) REFERENCES students(id) ON DELETE CASCADE,
  FOREIGN KEY (teacher_id) REFERENCES teachers(id)
);
