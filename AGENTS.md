# Quails - AI Agent Guidelines

## Project Overview

Quails is a Ruby on Rails application for tracking and sharing birdwatching activities. Users can log observations, map locations, attach photos, generate life/year/region lists, and write blog posts about birding adventures.

## Tech Stack

- **Framework**: Rails 8.1 (modular gems, not full rails gem)
- **Ruby**: >= 3.2
- **Database**: PostgreSQL (required, some queries are PG-specific)
- **Cache**: Redis (production)
- **Background Jobs**: GoodJob
- **Frontend**: Sprockets (CSS only) + jsbundling-rails (esbuild), HAML templates
- **Testing**: Minitest, Capybara, Playwright (system tests)
- **Styling**: SCSS (some use SASS), Tailwind CSS (`application2` layout)

## Project Structure

```
app/
  cells/           # View components (year progress, summary)
  channels/        # ActionCable channels
  controllers/     # Standard Rails + API namespace
  decorators/      # Decorator pattern for models
  formatters/      # Text formatting (wiki, paragraphs)
  helpers/         # View helpers
  jobs/            # Background jobs
  mailers/         # Email delivery
  models/          # ActiveRecord models + POROs
  views/           # HAML templates

lib/
  export/          # Data export utilities
  quails/          # Core application modules
  tasks/           # Rake tasks

test/
  controllers/     # Controller tests
  models/          # Model tests
  system/          # Playwright-based JS tests
  integration/     # Integration tests
  factories/       # FactoryBot factories
```

## Key Domain Models

- **Card**: An observation checklist for a specific date/location
- **Observation**: Individual bird sighting (belongs to Card and Species)
- **Species**: Bird species with taxonomy
- **Taxon**: Taxonomic classification
- **Locus**: Geographic location (hierarchical via ancestry gem)
- **PostCore**: Language-agnostic blog post (slug, topic, cover image). Owns `cards.post_core_id` and `observations.post_core_id` for attachment.
- **Post**: Per-language translation of a PostCore (title, body, face_date, status, lang, lj_data). Unique by `[post_core_id, lang]`. Admin create/edit is two-step: PostCore first via `/post_cores/new`, then translation via `/posts/new?post[post_core_id]=…&post[lang]=…`.
- **Image/Video/Media**: Attached media files
- **EbirdTaxon**: eBird taxonomy integration

## Development Commands

```bash
# Start database
docker compose up -d

# Setup (install deps, create/migrate DB)
bin/setup

# Run development server
bin/dev

# Run tests
bin/rails test:all                    # All tests
bin/rails test test/models/       # Model tests only
bin/rails test:system     # System tests (requires Playwright)

# Linting
bundle exec rubocop
# bundle exec haml-lint app/views

# Database
bin/rails db:migrate
bin/rails db:seed
```

## Coding Conventions

### Ruby/Rails

- Use `frozen_string_literal: true` pragma
- Follow RuboCop rules (see `.rubocop.yml`)
- Use HAML for views (not ERB)
- Use `simple_form` for forms
- Use `kaminari` for pagination
- Prefer scopes and query objects over complex controller logic

### Models

- Use `ApplicationRecord` as base class
- Validations go at the top of the model
- Use `acts_as_list` for orderable items
- Use `ancestry` for hierarchical data (Locus)
- `Locus` has denormalized cached ancestor fields (`cached_parent`, `cached_city`, `cached_subdivision`, `cached_country`) used **for building display names only** (e.g. `short_name` shows `cached_parent - name` for patch loci). They are NOT a general parent reference — `cached_parent_id` can be null even when the actual parent exists and is public (e.g. for countries/regions whose parent is already captured in a typed cached field). Never use these as a substitute for the real `parent` association or ancestry traversal.
- `cached_public_locus` is a separate denormalized field pointing to the nearest non-private ancestor (or self, if already public). It exists to avoid N+1 queries when rendering lifelists — the view calls `locus.public_locus` for every observation, which would otherwise walk up the ancestry chain per record. It is maintained automatically via callbacks (`before_update`, `after_create`, `after_save` cascade to descendants).

### Controllers

- RESTful actions preferred
- Use concerns for shared behavior (`AdministrativeConcern`, `LocalizationConcern`)
- Use decorators for view-specific logic

### CSS

- In CSS/SASS files, use `url(filename.png)` — just the bare filename, not full paths like `/assets/filename.png`. Sprockets resolves the path and adds a digest hash for cache busting.

### JavaScript

- Use `data-` attributes (not CSS classes) to detect whether a JS feature should initialize on a page
- esbuild modules self-initialize via `DOMContentLoaded`, guarded by `document.querySelector("[data-feature-name]")`
- Add corresponding `data: {feature_name: true}` to the Haml view element

### Testing

- Use FactoryBot for test data
- System tests use Playwright via `capybara-playwright-driver`
- Test file naming: `*_test.rb`
- Use `rails-controller-testing` for controller specs

## External Integrations

- **Flickr**: Photo management (`flickraw-cached`)
- **eBird**: Observation export (CSV)
- **LiveJournal**: Blog cross-posting
- **AWS S3**: File storage (ActiveStorage)
- **Honeybadger**: Error monitoring

## Environment Variables

Key variables (see `.env.TEMPLATE`):

- Database configuration
- Redis URL
- AWS credentials (S3)
- Flickr API keys
- Honeybadger API key

## Important Notes

1. **PostgreSQL Required**: Don't use SQLite; some queries use PG-specific features
2. **HAML Templates**: All views use HAML, not ERB
3. **Modular Rails**: Individual Rails components are loaded separately (not the full `rails` gem)
4. **Localization**: App supports multiple locales (see `config/locales/`)
5. **Image Processing**: Uses `image_processing` gem for variants

## Common Patterns

### Decorators

```ruby
# Instead of helpers, use decorators for model presentation
class CardDecorator < ModelDecorator
  def formatted_date
    observ_date.strftime("%B %d, %Y")
  end
end
```

### Lifelists

```ruby
# Various lifelist strategies in app/models/lifelist/
Lifelist::Advanced
  .over(params.permit(:year, :month, :day, :locus, :motorless, :exclude_heard_only))
  .sort(params[:sort])
```

### Search

```ruby
# Search classes in app/models/search/
Search::SpeciesSearch.new(query).find
```

## Agents Instructions

- Add and update tests for all new and changed code before committing.
- Check for tests verifying the same functionality.
- Keep documentation and comment concise. Don't explain what's obvious from the code (e.g. don't write 'Returns `true` if...'), and don't describe the change you made or how the code used to work.
- Before committing, run and fix rubocop and the tests. In Claude Code, hooks in `.claude/settings.json` do this (`rubocop -a` after each Ruby edit; rubocop and `test:all` before `git commit`, blocking on failure; skipped when only docs, CI, container or tooling files change; see `.claude/hooks/pre-commit-checks.sh`), so don't run the full suite separately before committing.
- The linter for this project is `bundle exec rubocop`. Do not run haml-lint unless specifically instructed.
- Avoid adding utility functions unrelated to a class or module's topic.
- When designing frontend, always make it responsive (check on smaller screen sizes).
- Be mindful of how it will present on text-based browsers (e.g. lynx) and for screen readers.
- When creating a bunch of homogenous elements, implement them using `<ul>` and `<li>`, even if they are not rendered visually as a list.
- Do not overuse icons.
- Don't truncate text unless explicitly asked.

### Log papercuts

When you hit a small friction while working — a tool call that missed and had to be retried, a confusing or undocumented setup step, a flaky command, a stale cache, a misleading error, a non-obvious gotcha — log it to `PAPERCUTS.md` by appending an entry. One or two sentences: what you were doing → what got in the way (a guess at the cause/fix is a bonus). Do this proactively, in the moment, even though none of these are blocking — logged together they show where the repo needs sanding down. This is distinct from what you accomplished and from tracked bugs. Do not add issues that you have fixed or are fixing.

## File Locations

- Routes: `config/routes.rb`
- Database schema: `db/schema.rb`
- Initializers: `config/initializers/`
- Rake tasks: `lib/tasks/`
- Test helpers: `test/test_helper.rb`
