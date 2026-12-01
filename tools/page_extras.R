#!/usr/bin/env Rscript
# tools/page_extras.R -- per-page additions to the rendered bs4_book, for the
# growth experiments (research-methods-mcp/docs/BOOK-EXPERIMENTS.md).
#
#   E7 "Cite this section": _cite_box.html (an after_body include) cites the book
#      on every page. This script rewrites the box on each chapter page so that it
#      cites that chapter, with its title and URL, in APA and BibTeX. The home page
#      and References keep the book-level citation.
#   E9 "Related in other books": up to three links per chapter from
#      experiments/e9-related.csv, put in the <!--rm-related--> slot above the cite
#      box. Plain URLs, no UTM tags: the dashboard counts referrals between the
#      book sites by host.
#
# Run from the repo root after render_book() and tools/postprocess_html.R, before
# generate_sitemap.R (tools/build.R and .github/workflows/book.yml do this):
#   Rscript tools/page_extras.R [dir]   (default: docs)
# The site URL is read from the `url:` field in index.Rmd. Running it twice is
# safe: the cite box is replaced between its markers and the related list is only
# added where the slot is still empty.

add_page_extras <- function(dir = "docs", related_csv = "experiments/e9-related.csv") {
  read_text <- function(p) readChar(p, file.size(p), useBytes = TRUE)
  write_text <- function(x, p) {
    con <- file(p, open = "wb"); on.exit(close(con))
    writeChar(x, con, eos = NULL, useBytes = TRUE)
  }
  html_unescape <- function(s) {
    s <- gsub("&lt;", "<", s, fixed = TRUE); s <- gsub("&gt;", ">", s, fixed = TRUE)
    s <- gsub("&quot;", "\"", s, fixed = TRUE); s <- gsub("&#39;", "'", s, fixed = TRUE)
    gsub("&amp;", "&", s, fixed = TRUE)
  }
  html_escape <- function(s) {
    s <- gsub("&", "&amp;", s, fixed = TRUE); s <- gsub("<", "&lt;", s, fixed = TRUE)
    gsub(">", "&gt;", s, fixed = TRUE)
  }
  bib_escape <- function(s) gsub("([&%$#_])", "\\\\\\1", s)

  base <- {
    l <- grep("^url:", readLines("index.Rmd", warn = FALSE), value = TRUE)[1]
    u <- gsub('^"|"$', "", trimws(sub("^url:\\s*", "", l)))
    if (grepl("/$", u)) u else paste0(u, "/")
  }
  book <- "Social Science Theory: A Field Guide to the Theories, Effects, and Frameworks Behind Research and Business"
  book_apa <- "Social science theory: A field guide to the theories, effects, and frameworks behind research and business"

  # Chapter title from <title>: "Chapter 6 Governance, Contracts, and Leadership |
  # Social Science Theory" -> "Governance, Contracts, and Leadership".
  page_title <- function(x) {
    t <- regmatches(x, regexpr("<title>[^<]*</title>", x, useBytes = TRUE))
    if (!length(t)) return(NA_character_)
    t <- sub("^<title>(.*)</title>$", "\\1", t)
    t <- sub("\\s*\\|\\s*Social Science Theory\\s*$", "", t)
    t <- sub("^Chapter [0-9]+ ", "", t)
    trimws(html_unescape(t))
  }
  # APA sentence case: lower-case every word but the first and the first after a
  # colon, and acronyms (CSR, VRIO). The chapter titles have no proper nouns.
  sentence_case <- function(s) {
    w <- strsplit(s, " ", fixed = TRUE)[[1]]
    first <- seq_along(w) == 1 | c(FALSE, grepl(":$", utils::head(w, -1)))
    acronym <- grepl("^[A-Z0-9]{2,}[[:punct:]]*$", w)
    w[!acronym] <- tolower(w[!acronym])
    up <- first & !acronym
    w[up] <- paste0(toupper(substr(w[up], 1, 1)), substring(w[up], 2))
    paste(w, collapse = " ")
  }

  cite_block <- function(title, url, key) {
    apa_title <- sentence_case(title)
    if (!grepl("[?!.]$", apa_title)) apa_title <- paste0(apa_title, ".")
    apa <- paste0("Nguyen, M. (2026). ", html_escape(apa_title),
                  " In <em>", book_apa, "</em>. Zenodo. ", url)
    bib <- paste0("@incollection{", key, ",\n",
                  "  author    = {Nguyen, Mike},\n",
                  "  title     = {", html_escape(bib_escape(title)), "},\n",
                  "  booktitle = {", book, "},\n",
                  "  publisher = {Zenodo},\n",
                  "  year      = {2026},\n",
                  "  url       = {", url, "}\n}")
    paste0("<!--rm-cite-start-->\n<details>\n<summary>Cite this section</summary>\n",
           "<p><strong>APA</strong></p>\n<p class=\"rm-cite-apa\">", apa, "</p>\n",
           "<p><strong>BibTeX</strong></p>\n<pre class=\"rm-cite-bibtex\">", bib, "</pre>\n",
           "</details>\n<!--rm-cite-end-->")
  }

  related <- if (file.exists(related_csv)) utils::read.csv(related_csv, stringsAsFactors = FALSE) else
    data.frame(page = character(), url = character(), title = character(), book = character())
  if (any(grepl("utm_", related$url, fixed = TRUE))) stop(related_csv, " has UTM-tagged URLs")
  related_block <- function(rows) {
    rows <- utils::head(rows, 3)
    items <- paste0("<li><a href=\"", rows$url, "\">", html_escape(rows$title),
                    "</a> (<em>", html_escape(rows$book), "</em>)</li>", collapse = "\n")
    paste0("<nav class=\"rm-related\" aria-label=\"Related in other books\">\n",
           "<p><strong>Related in other books</strong></p>\n<ul>\n", items, "\n</ul>\n</nav>")
  }

  files <- setdiff(list.files(dir, pattern = "[.]html$"), "404.html")
  book_level <- c("index.html", "references.html")
  n_cite <- n_rel <- 0L
  for (f in files) {
    p <- file.path(dir, f)
    x <- read_text(p)
    changed <- FALSE
    if (!f %in% book_level && grepl("<!--rm-cite-start-->", x, fixed = TRUE)) {
      title <- page_title(x)
      if (!is.na(title) && nzchar(title)) {
        key <- paste0("Nguyen2026SocialTheory-", sub("[.]html$", "", f))
        block <- cite_block(title, paste0(base, f), key)
        block <- gsub("\\", "\\\\", block, fixed = TRUE)  # literal backslashes in the replacement
        x <- sub("(?s)<!--rm-cite-start-->.*?<!--rm-cite-end-->", block, x, perl = TRUE, useBytes = TRUE)
        n_cite <- n_cite + 1L; changed <- TRUE
      }
    }
    rows <- related[related$page == f, , drop = FALSE]
    if (nrow(rows) && !grepl("class=\"rm-related\"", x, fixed = TRUE)) {
      block <- related_block(rows)
      if (grepl("<!--rm-related-->", x, fixed = TRUE)) {
        x <- sub("<!--rm-related-->", block, x, fixed = TRUE, useBytes = TRUE)
      } else {
        x <- sub("<div class=\"chapter-nav\">", paste0(block, "\n<div class=\"chapter-nav\">"),
                 x, fixed = TRUE, useBytes = TRUE)
      }
      n_rel <- n_rel + 1L; changed <- TRUE
    }
    if (changed) write_text(x, p)
  }
  missing <- setdiff(unique(related$page), files)
  if (length(missing)) warning(related_csv, " names pages not in ", dir, ": ", paste(missing, collapse = ", "))
  cat("page_extras:", n_cite, "chapter cite boxes,", n_rel, "related-books lists in", dir, "\n")
  invisible(TRUE)
}

local({
  args <- commandArgs(trailingOnly = TRUE)
  add_page_extras(if (length(args) && dir.exists(args[1])) args[1] else "docs")
})
