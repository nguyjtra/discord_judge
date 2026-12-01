# Sandbox & Support Ticketing System

I built this project so anyone can practice and test Python right inside Discord, even from a phone. When you send code in chat, my server runs it safely inside an isolated Docker container and replies with the result. If your code fails, you can ask the built-in AI to explain what went wrong, or open an IT support ticket that counts down live on the Admin web page.

## Try It Live (Hosted 24/7 on Google Cloud)

- Discord Server: https://discord.gg/Q6NqMCkuqW
- Admin Web Page: http://136.119.75.186/admin

What to do first (no coding required, just copy and paste in Discord):
1. Join the Discord server link above and type `*problems` to see the coding questions, or `*problem 1` to read question #1.
2. Copy and paste `*submit 1 a, b = map(int, input().split()); print(a + b)` to see the bot run Python in Docker and reply `ACCEPTED`.
3. Copy and paste `*submit 1 print(1 / 0)` to trigger an error, then type `*explain [id]` (using the submission ID the bot gives you) to get a plain-English fix from AI.
4. Type `*ticket Testing support timer`, click one of the priority buttons, and open http://136.119.75.186/admin to watch the countdown timer live.

![Admin Console Overview](./FE/asset/images/admin_img.png)

## How It Works

![System Workflow](./FE/asset/images/workflow.svg)

### 1. Code Runner in Docker
Submitted Python code is saved to MySQL as `Pending` and checked in the background so the server never freezes. Each test case runs inside a fresh `python:3.12-alpine` Docker container with internet disabled, read-only files, a 256MB memory cap, and a 1-2 second time limit so bad code or infinite loops cannot harm the server. Every container is force-removed right after it finishes.

![Problem List and Details on Discord](./FE/asset/images/problemShowCase.png)

![Accepted Submission on Discord](./FE/asset/images/accept.png)

### 2. AI Error Helper
When code crashes, the server finds the error line and grabs just 5 lines of code around it (2 lines above and 2 lines below) instead of sending the whole file, saving 80%-90% of the code sent on 25-50 line answers. Gemini explains the mistake and how to fix it, and the bot trims replies at 1,900 characters so they always fit inside Discord's 2,000-character limit.

![Runtime Error and AI Explanation on Discord](./FE/asset/images/error+AIsupport.png)

### 3. Support Tickets & Live Timer
Typing `*ticket [description]` posts two buttons in Discord: `Priority` (15-minute deadline for system issues) and `Necessary` (3-hour deadline for problem issues). When clicked, the server saves the ticket, sends a Gmail alert to the admin, and runs a 1-second countdown on the Admin page that automatically flips overdue tickets to `Expired`.

![IT Ticket Priority Selection on Discord](./FE/asset/images/ticket.png)

![Gmail Ticket Notification](./FE/asset/images/email_recieve.png)

## Database Design

![Database ERD](./FE/asset/images/erd.svg)

- `problems` and `test_cases`: Each coding question has its own set of input and expected output test cases.
- `problems` and `submissions`: Every submitted solution is stored with its final verdict, runtime, and any error output.
- `tickets`: Standalone table tracking IT support requests, deadlines, and resolution status (`Open`, `In-Progress`, `Solved`, `Expired`).

## All Bot Commands

- `*problems`: List all coding problems.
- `*problem [id]`: View details for one problem (example: `*problem 1`).
- `*submit [id] [code]`: Submit Python code for grading.
- `*explain [submission_id]`: Ask AI to explain and fix a failed submission.
- `*ticket [description]`: Send a support ticket with priority buttons.

## Tech Stack & Hosting

- Backend: Python 3.12, FastAPI, SQLAlchemy
- Database: MySQL
- Code Sandbox: Docker (`python:3.12-alpine`)
- Bot & Web UI: discord.py, HTML, Tailwind CSS, Alpine.js
- Services: Gemini API, Gmail SMTP
- Cloud Hosting: Running 24/7 on a Google Cloud Compute Engine Ubuntu VM with Docker, Nginx, and systemd
