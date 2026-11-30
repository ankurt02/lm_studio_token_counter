 
<!--
  LM Studio Token Counter
  Repository: https://github.com/ankurt02/lm_studio_token_counter

  Image assets expected:
  assets/logo.svg
  assets/dashboard.png
  assets/architecture.png
  assets/workflow.png
  assets/features/
-->

<p align="center">
  <img src="assets/app_icon.png" width="120" alt="LM Studio Token Counter Logo">
</p>

<h1 align="center">LM Studio Token Counter</h1>

<p align="center">
  <strong>A local-first token usage monitoring and analytics tool for LM Studio.</strong>
</p>

<!-- <div align="center" style="background-color: #161b22; border: 1px solid #30363d; border-radius: 8px; padding: 10px;">
  <p style="margin: 0; color: #8b949e;">
    ✨ This README.md was generated with AI assistance.
  </p>
</div> -->

> [NOTE]
> This README.md was generated with AI assistance.


<p align="center">
  Track inference activity, monitor token consumption, inspect usage statistics,
  and understand your local LLM workloads through a unified dashboard.
</p>

<p align="center">
  <a href="https://github.com/ankurt02/lm_studio_token_counter">
    <img src="https://img.shields.io/badge/Platform-Windows-0078D4?style=flat-square&logo=windows&logoColor=white" alt="Platform">
  </a>
  <img src="https://img.shields.io/badge/Frontend-Flutter-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter">
  <img src="https://img.shields.io/badge/Backend-Python-3776AB?style=flat-square&logo=python&logoColor=white" alt="Python">
  <img src="https://img.shields.io/badge/Database-SQLite-003B57?style=flat-square&logo=sqlite&logoColor=white" alt="SQLite">
  <img src="https://img.shields.io/badge/AI%20Runtime-LM%20Studio-7C3AED?style=flat-square" alt="LM Studio">
</p>

<p align="center">
  <a href="#-overview">Overview</a> •
  <a href="#-features">Features</a> •
  <a href="#-architecture">Architecture</a> •
  <a href="#-installation">Installation</a> •
  <a href="#-api-reference">API Reference</a> •
  <a href="#-security-and-privacy">Security</a>
</p>

---

## Table of Contents

- [Overview](#-overview)
- [Why This Project?](#-why-this-project)
- [Features](#-features)
- [Application Preview](#-application-preview)
- [Architecture](#-architecture)
- [How It Works](#-how-it-works)
- [Technology Stack](#-technology-stack)
- [Project Structure](#-project-structure)
- [Requirements](#-requirements)
- [Installation](#-installation)
- [Configuration](#-configuration)
- [API Reference](#-api-reference)
- [Data Storage](#-data-storage)
- [Security and Privacy](#-security-and-privacy)
- [Troubleshooting](#-troubleshooting)
- [Limitations](#-limitations)
- [Contributing](#-contributing)
- [License](#-license)

---

## 🔍 Overview

**LM Studio Token Counter** is a local-first monitoring application built to help developers understand and track their token consumption when working with locally hosted language models through [LM Studio](https://lmstudio.ai/).

LM Studio provides a convenient environment for downloading, loading, and interacting with local LLMs. However, when using multiple models, clients, and development workflows, keeping track of inference activity and token consumption across sessions can become difficult.

This project addresses that problem by combining:

- **Flutter:** A desktop-oriented monitoring interface.
- **Python:** A backend responsible for collecting, processing, and serving usage information.
- **SQLite:** Persistent storage for collected usage records.
- **LM Studio CLI:** A source of inference log events.
- **Local API Proxy:** An integration layer for supported OpenAI-compatible API requests.
- **Server-Sent Events (SSE):** Event-driven updates for the dashboard.

The result is a unified interface for monitoring local LLM usage without depending on an external analytics service.

### Design philosophy

- Local-first architecture.
- Minimal external dependencies.
- Persistent usage history.
- Event-driven updates instead of constant polling.
- Separation of frontend, backend, and data collection.
- Developer-friendly API integration.

---

## 💡 Why This Project?

When developing with local language models, it is useful to understand more than just the generated response.

Developers may want to know:

- How many tokens were consumed?
- Which models are being used most frequently?
- How much prompt and completion usage is being generated?
- How does usage change over time?
- How many inference requests have been made?
- What does the overall usage history look like?

Instead of manually inspecting logs or building separate scripts, this project brings usage information into one monitoring interface.

**The objective is simple: make local LLM usage observable.**

---

## ✨ Features

### 1. Token Usage Monitoring

Track token usage associated with supported inference activity.

Depending on the availability of usage metadata, the application can record:

- Prompt tokens.
- Completion tokens.
- Total tokens.
- Request activity.
- Model information.
- Timestamps.

### 2. Usage Analytics

Review aggregated usage information through the dashboard.

The analytics layer is designed to help visualize usage patterns and understand how local inference workloads evolve.

### 3. Persistent History

Usage records are stored in a local SQLite database.

This allows collected records to remain available across application restarts instead of relying exclusively on temporary in-memory state.

### 4. Live Dashboard Updates

The backend uses Server-Sent Events (SSE) to notify connected dashboard clients when relevant data changes.

This avoids repeatedly requesting the same information at fixed intervals.

### 5. LM Studio Log Collection

The backend integrates with the LM Studio CLI log stream:

```bash
lms log stream --json
```

The collector processes available log events and extracts relevant usage information.

### 6. OpenAI-Compatible API Proxy

The backend includes a proxy layer for supported OpenAI-compatible API requests.

This allows compatible clients to route requests through the local monitoring service.

### 7. Local Deployment

The application is designed to run on the developer's machine.

Its components communicate through local services, avoiding the need for a hosted analytics backend.

---

## 🖥️ Application Preview

> The following images are loaded from the repository's `assets/` directory. Replace the placeholders with actual application screenshots before publishing.

### Dashboard

<p align="center">
  <img src="assets/dashboard.png" width="80%" alt="LM Studio Token Counter Dashboard">
</p>

<!-- <p align="center">
  <sub>Usage monitoring and analytics dashboard.</sub>
</p> -->

<!-- ### Application Features

<p align="center">
  <img src="assets/features/usage-analytics.png" width="48%" alt="Usage Analytics">
  <img src="assets/features/request-history.png" width="48%" alt="Request History">
</p>

<p align="center">
  <sub>Usage analytics and request history.</sub>
</p> -->

<!-- ### Architecture Overview

<p align="center">
  <img src="assets/architecture.png" width="100%" alt="Project Architecture">
</p> -->

---

## 🏗️ Architecture

The application follows a modular architecture in which the frontend, backend, collection mechanisms, and persistence layer have separate responsibilities.

### High-level architecture

```mermaid
flowchart TB
    subgraph USER["User Environment"]
        USERCLIENT["Compatible API Client"]
        UI["Flutter Desktop Application"]
        LM["LM Studio"]
    end

    subgraph BACKEND["Python Backend"]
        PROXY["API Proxy"]
        COLLECTOR["Log Collector"]
        API["REST API"]
        SSE["SSE Event Stream"]
    end

    DB[("SQLite Database")]

    USERCLIENT --> PROXY
    PROXY --> LM
    PROXY --> DB

    LM --> COLLECTOR
    COLLECTOR --> DB

    DB --> API
    DB --> SSE

    API --> UI
    SSE --> UI
```

### Component responsibilities

| Component | Responsibility |
|---|---|
| Flutter frontend | Dashboard and user interface |
| Python backend | Application logic and API services |
| Log collector | Consumes LM Studio log events |
| API proxy | Routes supported inference requests |
| SQLite | Persistent usage records |
| REST API | Serves dashboard data |
| SSE | Delivers event-driven updates |

### Architectural principles

**Separation of concerns**

The frontend does not need to directly understand LM Studio's internal log collection mechanism. It communicates with the backend through defined interfaces.

**Persistent data**

SQLite provides a lightweight storage layer suitable for a locally running monitoring application.

**Event-driven communication**

SSE allows the backend to push updates to connected clients when new information becomes available.

---

## 🔄 How It Works

The project uses two complementary mechanisms for gathering usage information.

### 1. Log-based collection

The collector consumes the LM Studio CLI log stream.

```text
LM Studio
    |
    v
LM Studio CLI
    |
    v
lms log stream --json
    |
    v
Python Collector
    |
    v
Event Processing
    |
    v
SQLite Database
```

The collector processes available events and extracts supported metadata for persistence.

### 2. Proxy-based collection

Compatible API clients can send requests through the backend proxy.

```text
API Client
    |
    v
Python Proxy
    |
    v
LM Studio API
    |
    v
Model Inference
    |
    v
Response + Usage Metadata
    |
    v
Usage Processing
    |
    v
SQLite Database
```

The proxy provides another integration point for observing supported API requests and their associated usage metadata.

### 3. Live dashboard updates

When relevant information is recorded, the backend can notify connected dashboard clients through SSE.

```mermaid
sequenceDiagram
    participant C as Collector / Proxy
    participant DB as SQLite
    participant S as SSE Service
    participant UI as Flutter Dashboard

    C->>DB: Persist usage record
    DB-->>C: Record saved
    C->>S: Notify data change
    S-->>UI: Send SSE event
    UI->>S: Fetch updated statistics
    S-->>UI: Dashboard receives latest data
```

This approach avoids relying on continuous fixed-interval polling for every dashboard update.

---

## 🧰 Technology Stack

| Technology | Purpose |
|---|---|
| Flutter | Desktop user interface |
| Dart | Frontend development |
| Riverpod | Frontend state management |
| Python | Backend development |
| Flask | Backend HTTP services |
| SQLite | Local database |
| LM Studio | Local LLM runtime |
| LM Studio CLI | Log stream integration |
| Server-Sent Events | Event-driven dashboard updates |
| OpenAI-compatible API | Proxy integration |

---

## 📁 Project Structure

The repository is organized to keep the application source code and documentation assets separate.

```text
lm_studio_token_counter/
│
├── README.md
│
├── assets/
│   ├── logo.svg
│   ├── dashboard.png
│   ├── architecture.png
│   ├── workflow.png
│   │
│   └── features/
│       ├── usage-analytics.png
│       └── request-history.png
│
├── backend/
│   ├── app/
│   │   └── db/
│   │       └── repository.py
│   │
│   ├── collector.py
│   ├── proxy.py
│   └── ...
│
├── frontend/
│   └── ...
│
└── releases/
    └── windows/
        └── ...
```

**Note:** The tree above highlights the principal directories and known backend modules. Additional source files, configuration files, and generated artifacts may exist in the actual repository.

---

## ⚙️ Requirements

Before running the project, make sure the following tools are installed.

| Requirement | Purpose |
|---|---|
| Git | Clone the repository |
| Python 3 | Run the backend |
| Flutter SDK | Build and run the frontend |
| LM Studio | Run local language models |
| LM Studio CLI | Provide the log stream |
| Windows | Current documented target platform |

### Verify installations

```bash
git --version
python --version
flutter --version
lms --version
```

The `lms` command should be available in your terminal.

<!-- For LM Studio installation and documentation:

- [LM Studio](https://lmstudio.ai/)
- [LM Studio Developer Documentation](https://lmstudio.ai/docs/developer)

--- -->

<!-- ## 🚀 Installation

### Step 1. Clone the repository

```bash
git clone https://github.com/ankurt02/lm_studio_token_counter.git

cd lm_studio_token_counter
```

### Step 2. Set up the Python backend

Create a virtual environment:

```bash
cd backend

python -m venv .venv
```

Activate it on Windows PowerShell:

```powershell
.\.venv\Scripts\Activate.ps1
```

Install backend dependencies using the repository's dependency file:

```bash
pip install -r requirements.txt
```

> If your dependency file is located elsewhere, use its actual path.

### Step 3. Configure LM Studio

1. Install and open LM Studio.
2. Download and load a model.
3. Start the local server if required by your workflow.
4. Make sure the LM Studio CLI is accessible from the terminal.
5. Verify the log stream is available:

```bash
lms log stream --json
```

Keep the stream running while testing the collector.

### Step 4. Start the backend

Run the backend using the project's configured entry point.

For example, if the application exposes a Flask entry module:

```bash
python app.py
```

The exact startup command depends on the entry point configured in the repository.

### Step 5. Set up the Flutter frontend

Open another terminal:

```bash
cd frontend

flutter pub get
```

Run the application:

```bash
flutter run -d windows
```

If a prebuilt Windows release is available, users can use that instead of building the frontend from source.

--- -->

## 🔧 Configuration

The application uses a local backend service and an LM Studio instance.

Before starting the application, verify that the following values match your local setup:

| Configuration | Description |
|---|---|
| Backend host | Local backend address |
| Backend port | Port used by the Python service |
| LM Studio host | Address of the LM Studio server |
| LM Studio port | Port configured in LM Studio |
| Database location | Local SQLite database path |
<!-- 
### Default local endpoints

The following endpoints are used by the documented application workflow:

**Backend dashboard API**

```http
GET http://127.0.0.1:8080/api/stats/logs?range=1d&limit=20
```

**Proxy endpoint**

```http
POST http://127.0.0.1:8080/agent/{agent_name}/v1/chat/completions
```

Replace `{agent_name}` with the configured agent name.

> Make sure the frontend and backend use the same host and port configuration.

---

## 🔌 API Reference

The backend exposes HTTP endpoints for dashboard data and compatible API requests.

### 1. Retrieve usage statistics

```http
GET /api/stats/logs?range=1d&limit=20
```

Example:

```bash
curl "http://127.0.0.1:8080/api/stats/logs?range=1d&limit=20"
```

This endpoint retrieves log statistics for the requested time range and result limit.

### 2. OpenAI-compatible chat completions proxy

```http
POST /agent/{agent_name}/v1/chat/completions
```

Example request:

```bash
curl -X POST \
  http://127.0.0.1:8080/agent/default/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "model": "your-loaded-model",
    "messages": [
      {
        "role": "user",
        "content": "Explain how a REST API works."
      }
    ],
    "temperature": 0.7
  }'
```

The request is routed through the backend proxy to the configured LM Studio integration.

**Important:** This example assumes an agent named `default` exists. Replace it with an actual configured agent. The model name must match a model available in LM Studio.

### 3. Server-Sent Events

The application uses SSE for event-driven dashboard updates.

SSE is a one-way communication mechanism in which the server sends events to connected clients over an HTTP connection.

It is useful when the dashboard needs to react to newly available information without continuously polling the backend.

--- -->

## 🗄️ Data Storage

SQLite is used for local persistence.

The database layer is responsible for storing collected usage records and making them available to the backend's reporting endpoints.

### Why SQLite?

- No separate database server required.
- Simple local deployment.
- Persistent storage across application restarts.
- Suitable for a single-user desktop monitoring application.
- Easy to back up and inspect.

### Data considerations

The exact database schema and retention behavior depend on the implementation.

Users should inspect the repository's database configuration before manually modifying or deleting database files.

---

## 🔐 Security and Privacy

Privacy is an important consideration when working with local language models.

This project is designed around local execution and local data storage.

### Local-first processing

The application is intended to run on the user's machine, with the backend and SQLite database hosted locally.

### No unnecessary external analytics dependency

The monitoring architecture does not require a separate hosted analytics platform.

### API proxy considerations

The proxy is an additional network boundary between compatible clients and LM Studio.

Users should:

- Keep the backend bound to localhost unless remote access is explicitly required.
- Avoid exposing the proxy directly to the public internet.
- Use appropriate authentication and access controls before enabling remote access.
- Avoid sharing API credentials in screenshots, logs, or issue reports.
- Review the proxy configuration before routing sensitive workloads through it.

### Data collection transparency

Token usage monitoring should not be confused with prompt or response content collection.

The application should only retain the fields explicitly implemented by its collector and proxy.

Review the source code and database schema to establish exactly which fields are persisted.

### Important security note

Local execution does not automatically guarantee complete security.

If the backend or proxy is exposed to another device or network, appropriate authentication, authorization, and network restrictions should be configured.

---

## 🛠️ Troubleshooting

### `lms` command not found

The LM Studio CLI may not be installed or available in the current terminal's PATH.

**Try:**

1. Open LM Studio.
2. Check the CLI installation and availability.
3. Restart your terminal.
4. Run:

```bash
lms --version
```

### Collector is not receiving events

Check whether the LM Studio log stream is accessible:

```bash
lms log stream --json
```

Verify that LM Studio is running and that the CLI can access its log stream.

### Dashboard is not updating

Check the following:

- Is the Python backend running?
- Is the frontend pointing to the correct backend address?
- Is the SSE connection established?
- Are new events being collected?
- Are records being persisted successfully?

### API proxy requests are failing

Verify:

- LM Studio is running.
- The required model is loaded.
- The configured upstream address is correct.
- The agent name is valid.
- The request follows the supported API format.

### Database issues

If the database is unavailable or corrupted:

1. Stop the backend.
2. Back up the existing database.
3. Inspect the backend logs.
4. Follow the project's database initialization procedure.

Do not delete the database without backing it up if you need to preserve usage history.

---

## ⚠️ Limitations

A few distinctions are important when interpreting token usage.

### Token usage versus context window

These are not the same measurement.

- **Token usage:** Tokens associated with an inference request, such as prompt and completion usage.
- **Context window:** The maximum or configured amount of context a model can process.

A request's token usage does not necessarily represent the model's entire active context window.

### Metadata availability

The availability of token counts depends on the source of the information.

Some events may contain complete usage metadata, while others may not expose all fields.

The application should not be assumed to reconstruct exact token counts when the source does not provide them.

### Collection coverage

The collector and proxy observe different integration paths.

Requests that bypass the configured proxy may not appear in proxy-collected records. Likewise, log collection depends on the events exposed by LM Studio.

For this reason, the dashboard should be understood as a view of the supported and observed usage sources, not necessarily a universal record of every possible LM Studio interaction.

---

## 🤝 Contributing

Contributions, bug reports, and suggestions are welcome.

If you would like to contribute:

1. Fork the repository.
2. Create a feature branch.
3. Make your changes.
4. Test the frontend and backend.
5. Submit a pull request with a clear description.

### Suggested contribution areas

- Additional usage analytics.
- Improved dashboard visualizations.
- Better event processing.
- Database optimization.
- Additional API integrations.
- Export functionality.
- Improved error handling.
- Documentation and testing.

### Reporting issues

When opening an issue, include:

- A clear description of the problem.
- Steps to reproduce it.
- Relevant error messages.
- Application and environment details.

Avoid attaching API keys, credentials, or sensitive prompt contents.

---

## 🗺️ Future Improvements

Potential directions for future development include:

- [ ] Support for Macbook/macOS.
- [ ] Support of more LLM Inference Tools.
- [ ] Better UI, more themes.
- [ ] More detailed model-wise analytics.
- [ ] Advanced usage filtering.
- [ ] Historical usage comparisons.
- [ ] Exportable reports.
- [ ] Configurable dashboard views.
- [ ] Responsive UI.

---
<!-- 
## 📄 License

This project is distributed under the license specified in the repository.

If you intend to publish it as an open-source project, add a `LICENSE` file and replace this section with the appropriate license name and terms.

--- -->

## 👨‍💻 Author

**Ankur Tiwary**

Developer interested in Flutter, backend engineering, local AI systems, and building practical developer tools.

<p align="center">
  <a href="https://github.com/ankurt02">GitHub</a>
  •
  <a href="https://hi-ankurt.online">Portfolio</a>
</p>

---

<p align="center">
  <strong>Built for developers who run AI locally.</strong>
</p>

<p align="center">
  If you find this project useful, consider giving the repository a ⭐
</p>
