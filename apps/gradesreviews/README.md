# Grades Reviews

Shows a business's reviews from [Grades.com](https://www.grades.com), a review management platform, on your display:

- the average star rating, with stars
- the total number of reviews
- how many reviews need a reply (optional)
- the newest review, scrolling along the bottom (optional)

![Grades Reviews preview with sample data](gradesreviews.webp)

The preview uses sample data. Without an API key the app shows the same sample screen, marked "SAMPLE DATA".

## Setup

1. Create a Grades.com API key with the `companies:read` and `reviews:read` scopes at <https://my.grades.com/connect>.
2. Paste the key into **Grades.com API key**. It is stored as a secret.
3. Pick the business to show from **Business**. If you have one business, it is picked for you.

The app is read-only: it never posts, replies or contacts anyone. It uses the Grades.com Reviews API (`https://app.grades.com/api/v1`) and caches answers: the business list for an hour, ratings and reviews for 10 minutes.

## Errors

If the key is not accepted, lacks a scope, the business is gone or Grades.com is busy, the app shows a short message instead.
