<script setup lang="ts">
import { contactEmail, githubPrivacyUrl, repositoryUrl } from '../data/links'
</script>

<template>
  <article class="page privacy">
    <h1>Privacy statement</h1>
    <p class="muted">Last updated on <time datetime="2026-12-22">22 December 2026</time></p>
    <p>
      This statement covers the Lorem Arcade app for Android, this website and the browser version of the
      games on it. Kobe Brandt develops them and is responsible for them. In short: there are no accounts,
      ads or trackers, and your game progress stays on your own device.
    </p>

    <h2>What the games store</h2>
    <ul>
      <li>
        Your game progress: levels reached, stars, best scores and times, daily puzzle results,
        achievements, when you last played a game, unfinished levels and which tutorials you have seen.
      </li>
      <li>
        Your settings: such as sound, music, vibration, theme, color-blind mode, and the order, favorites and
        hidden games on the home screen.
      </li>
    </ul>
    <p>
      In the Android app this data is kept in the app's private storage. In the browser version it is kept
      in your browser's local storage for this website. It is never sent to me or to anyone else, and the
      two versions do not share it.
    </p>
    <p>
      To delete it, clear the app's data in your Android settings or uninstall the app. In a browser, clear
      the site data of this website.
    </p>

    <h2>What the app and the site do not do</h2>
    <ul>
      <li>No accounts, sign-in or personal details.</li>
      <li>No analytics, ads or crash reporting.</li>
      <li>No tracking cookies.</li>
      <li>No access to your location, camera, microphone or contacts.</li>
      <li>The Android app does not ask for the internet permission, so it cannot send anything.</li>
    </ul>

    <h2>Visiting this website</h2>
    <p>
      This website is hosted on GitHub Pages, a service of GitHub. To show you a page, GitHub receives your
      IP address and technical details such as your browser type and the page you ask for. GitHub logs and
      stores visitors' IP addresses for security purposes, as described in the
      <a :href="githubPrivacyUrl">GitHub privacy statement</a>. I do not get to see those logs. The fonts,
      images and games all come from this website itself, not from other companies.
    </p>

    <h2>Sharing and backups</h2>
    <p>
      You can share a daily puzzle result (the day and your number of taps), a level code, or a backup of
      your progress and settings. You choose where it goes, and nothing is shared unless you do it yourself.
      The privacy policy of the app or service you pick applies to what you share. A backup holds
      everything listed under “What the games store”.
    </p>

    <h2>Downloading the Android app</h2>
    <p>
      The app is downloaded from <a :href="`${repositoryUrl}/releases`">GitHub</a>. GitHub may collect data
      when you visit it or download a file, as described in the
      <a :href="githubPrivacyUrl">GitHub privacy statement</a>.
    </p>

    <h2>Children</h2>
    <p>The games ask no one for personal data, including children under 13.</p>

    <h2>Changes</h2>
    <p>
      If this statement changes, this page and the date at the top are updated. If the app or the site ever
      starts collecting data, this page will say so before that version is released.
    </p>

    <h2>Contact</h2>
    <p>
      Questions about this statement, or a request under the GDPR: email
      <a :href="`mailto:${contactEmail}`">{{ contactEmail }}</a>.
    </p>
  </article>
</template>

<style scoped>
.privacy {
  max-width: 44rem;
  padding-top: 2.5rem;
}

h1 {
  font-size: clamp(2.5rem, 7vw, 4rem);
}

h2 {
  margin-top: 3rem;
  font-size: 1.5rem;
}

p,
ul {
  margin-block: 1rem 0;
}

ul {
  padding-left: 1.25rem;
}

li + li {
  margin-top: 0.5rem;
}

li::marker {
  color: var(--mint);
}
</style>
