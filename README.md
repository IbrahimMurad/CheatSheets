# CheatSheets Collection

A comprehensive collection of developer cheat sheets for quick reference. Each cheat sheet contains essential commands, patterns, and best practices.

## 📚 Available Cheat Sheets

### Backend Development
- **[Django](./django_cheat_sheet.md)** - Complete Django framework commands and patterns
  - Project setup and management
  - Models and migrations
  - Testing and deployment
  - Custom management commands
  - Performance optimization tips

- **[PostgreSQL](./postgresql_cheat_sheet.md)** - PostgreSQL database management
  - Connection and basic operations
  - Advanced queries and optimizations
  - Full-text search
  - JSON operations
  - Partitioning and views
  - Performance monitoring

### Caching & Data Stores
- **[Redis](./redis.md)** - Redis commands and use cases
  - Basic data structures (strings, hashes, lists, sets, sorted sets)
  - Advanced features (streams, HyperLogLog, geospatial)
  - Transactions and pub/sub
  - Performance monitoring
  - Common use cases (caching, sessions, rate limiting, leaderboards)

### Project Setup (my own template) ⭐ start here for any Django project
- **[Project Setup Roadmap](./project-setup/00_roadmap.md)** - Ordered phases, from an empty folder to a deployed HTTPS site
  - [0 Machine tools](./project-setup/01_machine_tools.md) · [1 Git repo](./project-setup/02_git_repo_skeleton.md) · [2 uv + Django](./project-setup/03_uv_django_project.md) · [3 Quality gates](./project-setup/04_quality_gates.md) · [4 Env + settings](./project-setup/05_env_settings.md)
  - [5 Local Docker](./project-setup/06_local_docker.md) · [6 CI](./project-setup/07_ci_github_actions.md) · [7 Production images](./project-setup/08_production_images.md) · [8 GHCR](./project-setup/09_ghcr_registry.md) · [9 Server & deploys](./project-setup/10_deploy_server.md)
  - [Add-ons: Redis + Celery](./project-setup/11_addons.md)
- **[django-starter](./django-starter/SKILL.md)** - The whole roadmap as one script: `django-starter/new-project.sh` (prompts like cookiecutter, one commit per phase)

### Python Tooling
- **[uv](./uv_cheat_sheet.md)** - Python versions, dependencies, lock file, `uv run`, uv in Docker
- **[ruff & mypy](./ruff_mypy_cheat_sheet.md)** - Lint, format, type-check (django-stubs)
- **[pytest](./pytest_cheat_sheet.md)** - pytest-django, fixtures, factory-boy, coverage
- **[pre-commit](./pre_commit_cheat_sheet.md)** - Git hooks, local hooks via `uv run`, autoupdate
- **[just](./just_cheat_sheet.md)** - The project's command runner (`justfile`)

### Version Control & DevOps
- **[Docker](./docker_cheat_sheet.md)** - Docker containerization and orchestration
  - **[My Django stack](./docker_cheat_sheet.md#my-django-stack)**: compose patterns, uv Dockerfiles, problems I've hit
  - Installation (Linux, macOS, Windows)
  - Container and image management
  - Networking and volumes
  - Docker Compose
  - Dockerfile best practices
  - Storage cleanup and optimization
  - Troubleshooting common issues
  - Security and performance tips
  - Multi-platform builds

- **[GitHub Actions](./github_actions_cheat_sheet.md)** - Workflows, CI with Postgres, GHCR publishing, Dependabot

- **[Reverse Proxy: Traefik & nginx](./reverse_proxy_cheat_sheet.md)** - TLS with Let's Encrypt, routing, media, testing with curl

- **[Git & GitHub](./git_github_cheat_sheet.md)** - Git version control and GitHub workflows
  - Basic Git operations
  - Branching and merging strategies
  - Advanced features (cherry-pick, rebase, bisect)
  - GitHub CLI (gh)
  - Git hooks and aliases
  - Best practices and troubleshooting

- **[Git — My Workflow](./git_my_workflow.md)** - Mental model + my routine: branches, Claude/Copilot & Dependabot PRs, server pulls
- **[Git — Scenarios](./git_scenarios.md)** - "Something went wrong, what do I type?" playbook for my stack

- **[SSH](./ssh_cheat_sheet.md)** - SSH usage and security
  - Key generation and management
  - Remote server connections
  - SSH tunneling and port forwarding
  - SCP and SFTP file transfers
  - Security best practices
  - Comprehensive troubleshooting guide

### Frontend Development
- **[Next.js Google Fonts](./next-google-fonts.md)** - Next.js font optimization
  - Font import and configuration
  - Multiple fonts setup
  - Variable fonts
  - Tailwind CSS integration
  - Performance best practices
  - Complete font list

## 🚀 Quick Start

Each cheat sheet is designed to be self-contained and easy to navigate. Simply click on the cheat sheet you need, or browse through the repository.

### How to Use

1. **Browse**: Click on any cheat sheet link above
2. **Search**: Use Ctrl+F (Cmd+F on Mac) to find specific commands
3. **Copy**: Copy commands directly from the cheat sheets
4. **Bookmark**: Save frequently used cheat sheets for quick access

## 📖 Cheat Sheet Format

Each cheat sheet includes:
- **Command Tables** - Quick reference tables with descriptions
- **Code Examples** - Real-world usage examples
- **Best Practices** - Recommended approaches and patterns
- **Common Patterns** - Frequently used code snippets
- **Troubleshooting** - Solutions to common issues

## 🤝 Contributing

Contributions are welcome! If you'd like to:
- Add a new cheat sheet
- Improve existing content
- Fix errors or typos
- Suggest improvements

Please feel free to submit a pull request.

## 📝 Cheat Sheet Details

### Docker Cheat Sheet
Complete Docker containerization guide covering:
- Installation on multiple platforms
- Container and image management
- Networking and storage (volumes)
- Docker Compose for multi-container apps
- Dockerfile best practices and optimization
- Registry operations
- Storage cleanup strategies
- Common issues and troubleshooting
- Security best practices
- Performance optimization tips
- Multi-platform builds

### Django Cheat Sheet
Comprehensive guide for Django development including:
- Project initialization and app creation
- Database migrations and model management
- User authentication and permissions
- Testing strategies
- Static file management
- Deployment best practices

### PostgreSQL Cheat Sheet
In-depth PostgreSQL reference covering:
- Database and table operations
- Advanced SQL queries
- Window functions and CTEs
- JSON operations
- Full-text search
- Performance optimization
- Backup and restore

### Redis Cheat Sheet
Complete Redis command reference including:
- All data structures
- Advanced features (Streams, HyperLogLog, Geospatial)
- Pub/Sub messaging
- Transactions and scripting
- Real-world use cases with examples
- Performance monitoring

### Git & GitHub Cheat Sheet
Extensive Git guide featuring:
- Basic and advanced Git commands
- Branch management strategies
- Collaborative workflows
- GitHub CLI usage
- Git hooks and customization
- Troubleshooting common issues

### SSH Cheat Sheet
Comprehensive SSH documentation with:
- Key generation and authentication
- Remote connection management
- File transfer methods (SCP, SFTP)
- Tunneling and port forwarding
- Security configurations
- Detailed troubleshooting section

### Next.js Google Fonts Cheat Sheet
Next.js font optimization guide covering:
- Basic and advanced font configuration
- Multiple font management
- Tailwind CSS integration
- Performance optimization
- Complete list of available Google Fonts
- Common patterns and use cases

## 🔍 Quick Command Search

Looking for a specific command? Here are some quick links:

### Most Common Commands

**Docker:**
- `docker run <image>` - Run a container
- `docker ps` - List running containers
- `docker build -t <name> .` - Build image from Dockerfile
- `docker compose up -d` - Start services with Docker Compose
- `docker system prune -a` - Clean up unused resources

**Django:**
- `python manage.py runserver` - Start development server
- `python manage.py makemigrations` - Create migrations
- `python manage.py migrate` - Apply migrations

**Git:**
- `git status` - Check repository status
- `git add .` - Stage all changes
- `git commit -m "message"` - Commit changes

**PostgreSQL:**
- `psql -U username -d database` - Connect to database
- `\dt` - List tables
- `\d table_name` - Describe table

**Redis:**
- `redis-cli` - Start Redis CLI
- `SET key value` - Set a value
- `GET key` - Get a value

**SSH:**
- `ssh user@host` - Connect to server
- `ssh-keygen -t ed25519` - Generate SSH key
- `ssh-copy-id user@host` - Copy public key to server

## 📊 Cheat Sheet Statistics

- **Total Cheat Sheets**: 17 + the 11-step project setup guide
- **Total Commands**: 700+
- **Examples**: 150+
- **Use Cases**: 75+

## 🎯 Use Cases

These cheat sheets are perfect for:
- **Developers** learning new technologies
- **DevOps Engineers** managing infrastructure
- **Students** studying for exams or working on projects
- **Teams** standardizing workflows
- **Interview Preparation** reviewing key concepts

## 📱 Accessing on Mobile

All cheat sheets are markdown-based and mobile-friendly. You can:
- View directly on GitHub mobile app
- Clone the repository for offline access
- Use GitHub Pages if enabled

## 🔄 Updates

This collection is regularly updated with:
- New commands and features
- Community feedback
- Best practices from industry
- Security updates

## 📄 License

Feel free to use these cheat sheets for personal or commercial projects.

## ⭐ Support

If you find these cheat sheets helpful:
- Star this repository
- Share with your team
- Contribute improvements
- Report issues

---

**Last Updated**: December 2026

**Maintained by**: Community Contributors

Happy coding! 🚀
