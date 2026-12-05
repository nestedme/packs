---
name: social-media
description: >-
  Manage X (Twitter) and LinkedIn using the x and linkedin MCP servers. Use
  when reading profiles, timelines, analytics, or comments; drafting content;
  publishing posts or tweets with images, videos, or PDF carousels; or
  managing LinkedIn Company Pages and Showcase Pages.
---

# Social Media (X and LinkedIn)

The `standard-social` pack attaches two MCP servers over stdio:

| Server | Binary | Capabilities |
| --- | --- | --- |
| `x` | `mcp-x` | 89 X API v2 tools, 7 static resources, 6 resource templates, 8 prompts |
| `linkedin` | `mcp-linkedin` | 68 LinkedIn REST tools, 5 static resources, 6 resource templates, 8 prompts |

## First check

Before calling platform endpoints in a new session, call `server_status` on `x` or `linkedin`:

- Confirm `ready: true` and `missingCredentials: []`.
- Never log, echo, or ask the user to paste tokens into files or commits.
- Use `x://rate-limits` and `linkedin://rate-limits` to inspect live rate limits.
- Use `x://reference/query-operators` and `linkedin://reference/urns-and-scopes` for offline syntax and scope guides.

## Safety rules

Public posts, replies, comments, reactions, direct messages, and deletes affect real accounts immediately.

1. Show the exact draft text, target account/page (personal profile, Company Page, or Showcase Page), visibility, and attached media before calling any write tool.
2. Wait for explicit user approval before calling `create_post`, `edit_post`, `delete_post`, `create_comment`, `delete_comment`, `send_dm_*`, `create_group_dm`, `follow_user`, `block_user`, `create_event`, or ad write tools.
3. For destructive actions (`delete_post`, `delete_comment`, `delete_list`, `unfollow_*`), confirm the exact post ID or URN first.

## Posting with media

### X (`x` server)

1. Upload each media item with `upload_media` (provide `file_path` or `media_base64`, `media_type`, `media_category`, and accessible `alt_text`).
   - For large videos or manual chunk control, use `upload_media_init` → `upload_media_append` → `upload_media_finalize` → `get_media_upload_status` → `create_media_metadata`.
2. Call `create_post` with `text` and `media_ids` (up to 4 media IDs, plus optional `tagged_user_ids`).
3. For Direct Messages with media, pass `attachment_media_ids` to `send_dm_to_participant`, `send_dm_to_conversation`, or `create_group_dm`.

### LinkedIn (`linkedin` server)

1. Upload the asset first:
   - **Image:** `upload_image` (`file_path` or `data_base64`, `content_type`, optional `owner_urn`) → returns `urn:li:image:...`.
   - **Video:** `upload_video` (`file_path` or `data_base64`, `content_type`, optional `owner_urn`) → returns `urn:li:video:...`.
   - **PDF / PPT / DOC Carousel:** `upload_document` (`file_path` or `data_base64`, `content_type`, optional `owner_urn`) → returns `urn:li:document:...`.
2. Publish the post with `create_post`:
   - Single image, video, or document: pass `media_urn`, plus optional `media_title` and `media_alt_text`.
   - Multi-image post (2–20 images): pass `multi_image_urns: [{ id, alt_text }]`.
   - When posting as a Company Page or Showcase Page, set `owner_urn` during media upload AND `author` in `create_post` to that same `urn:li:organization:<id>`.

## LinkedIn Showcase Page management

On LinkedIn's REST API, a Showcase Page is an organization with `organizationType: "SHOWCASE"` and URN `urn:li:organization:<showcaseId>`.

| Task | Tool call |
| --- | --- |
| Find pages you administer (includes Showcase Pages) | `get_my_organization_acls` |
| List Showcase Pages under a parent Company Page | `get_showcase_pages` with `parent_organization_urn` |
| Inspect Showcase Page details | `get_organization` with `organization_id` |
| Upload media for a Showcase Page | `upload_image` / `upload_video` / `upload_document` with `owner_urn: "urn:li:organization:<id>"` |
| Publish post, poll, article, or reshare as Showcase Page | `create_post` / `create_poll_post` / `create_article_post` / `reshare_post` with `author: "urn:li:organization:<id>"` |
| Read posts published by Showcase Page | `get_posts_by_author` with `author_urn: "urn:li:organization:<id>"` |
| Comment, edit/delete comment, react, or like as Showcase Page | `create_comment` / `update_comment` / `delete_comment` / `create_reaction` / `delete_reaction` / `create_like` / `delete_like` with `actor_urn: "urn:li:organization:<id>"` |
| Showcase follower, share, and page analytics | `get_organization_follower_count`, `get_organization_follower_statistics`, `get_organization_share_statistics`, `get_organization_page_statistics` |

## Handling API errors

- **401 Unauthorized:** Token is invalid or expired (`X_ACCESS_TOKEN` expires in 2 hours; `LINKEDIN_ACCESS_TOKEN` expires in 60 days). Tell the user to refresh the deployment secret binding.
- **403 Forbidden:** Token lacks the required OAuth scope, LinkedIn Product approval (such as Community Management API for Company/Showcase Pages), or X API tier. Report the exact scope/product needed and stop retrying.
- **426 Upgrade Required (LinkedIn):** The monthly `LINKEDIN_API_VERSION` header was sunset. Tell the user to update `LINKEDIN_API_VERSION` to a current `YYYYMM` value in the pack environment.
- **429 Too Many Requests:** Report the reset timestamp from the error or `rate-limits` resource and wait rather than looping.
