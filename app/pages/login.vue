<script setup lang="ts">
definePageMeta({ layout: false });

const supabase = useSupabaseClient();
const user = useSupabaseUser();
const route = useRoute();
const email = ref("");
const password = ref("");
const loading = ref(false);
const errorMessage = ref("");
useFeedbackToast(null, errorMessage, { errorTitle: "Kyçja dështoi" });

async function login() {
  errorMessage.value = "";
  loading.value = true;

  const { error } = await supabase.auth.signInWithPassword({
    email: email.value,
    password: password.value,
  });

  if (error) {
    loading.value = false;
    errorMessage.value = error.message;
    return;
  }

  // The Supabase module fills the user in the background. Set it before
  // navigating, or the auth middleware sends us straight back to /login.
  const { data } = await supabase.auth.getClaims();
  user.value = data?.claims ?? null;

  await navigateTo("/");
  loading.value = false;
}

onMounted(() => {
  if (route.query.inactive === "1")
    errorMessage.value =
      "Llogaria jote nuk është aktive. Kontakto HR-në ose Drejtorin.";

  const confirmationUrl = route.query.confirmation_url;
  if (typeof confirmationUrl === "string" && confirmationUrl) {
    window.location.replace(
      `/auth/confirm?confirmation_url=${encodeURIComponent(confirmationUrl)}`,
    );
    return;
  }

  const hash = window.location.hash;

  // Supabase invite links may return to the configured Site URL with
  // the session in the URL hash. Forward those sessions to password setup.
  if (hash.includes("access_token=") || hash.includes("type=invite")) {
    window.location.replace(`/auth/confirm${hash}`);
    return;
  }

  if (hash.includes("error_code=otp_expired")) {
    errorMessage.value = "Ftesa ka skaduar. Kërko dërgimin e një ftese të re.";
    window.history.replaceState({}, "", window.location.pathname);
  }
});
</script>

<template>
  <main class="login-page">
    <div class="login-artwork" aria-hidden="true"></div>
    <div class="login-layout">
      <section class="login-panel" aria-labelledby="login-title">
        <div class="login-header text-center">
          <div class="login-logo">
            <img
              class="login-logo-image object-contain"
              src="/images/Logo_ATOMX_Staff.png"
              alt="AtomX Staff"
              width="1536"
              height="1024"
              fetchpriority="high"
            />
          </div>
          <h1
            id="login-title"
            class="login-title font-semibold tracking-tight text-slate-900"
            style="font-family: Aptos, sans-serif"
          >
            Mirë se erdhe
          </h1>
          <p class="login-description mt-2 text-slate-600">
            Kyçu në panelin e menaxhimit të stafit
          </p>
        </div>

        <form class="login-form" @submit.prevent="login">
          <UFormField
            label="Email"
            name="email"
            required
            :ui="{ label: 'login-label text-slate-700' }"
          >
            <UInput
              v-model="email"
              type="email"
              autocomplete="username"
              icon="i-lucide-mail"
              size="lg"
              placeholder="emri@atomx-solutions.com"
              class="w-full"
              :ui="{
                base: 'login-input bg-white/80 text-slate-900 placeholder:text-slate-400 ring-slate-300 focus-visible:ring-blue-500',
                leadingIcon: 'login-input-icon text-slate-500',
              }"
              required
            />
          </UFormField>

          <UFormField
            label="Fjalëkalimi"
            name="password"
            required
            :ui="{ label: 'login-label text-slate-700' }"
          >
            <UInput
              v-model="password"
              type="password"
              autocomplete="current-password"
              icon="i-lucide-lock-keyhole"
              size="lg"
              placeholder="••••••••"
              class="w-full"
              :ui="{
                base: 'login-input bg-white/80 text-slate-900 placeholder:text-slate-400 ring-slate-300 focus-visible:ring-blue-500',
                leadingIcon: 'login-input-icon text-slate-500',
              }"
              required
            />
          </UFormField>

          <UButton
            type="submit"
            label="Kyçu"
            block
            size="lg"
            :loading="loading"
            class="login-submit cursor-pointer justify-center bg-blue-600 text-white hover:bg-blue-700"
          />
        </form>

        <p class="login-footer text-center text-slate-500">
          AtomX Solutions · Staff Management
        </p>
      </section>
    </div>
  </main>
</template>

<style scoped>
.login-page {
  --login-font-size: clamp(1rem, 0.7rem + 0.36vw, 1.25rem);
  position: relative;
  display: flex;
  min-height: 100vh;
  min-height: 100svh;
  padding: clamp(1.25rem, 4vh, 4rem) clamp(1.25rem, 4vw, 8rem);
  color-scheme: light;
  background: #edf5ff url("/images/Background_login.png") center / cover
    no-repeat;
}

.login-layout {
  position: relative;
  z-index: 1;
  display: grid;
  grid-template-columns: minmax(0, 0.9fr) minmax(0, 1.1fr);
  align-items: center;
  width: min(100%, 2560px);
  margin: auto;
}

.login-artwork {
  display: none;
}

.login-panel {
  grid-column: 2;
  justify-self: center;
  width: min(100%, clamp(26rem, 30vw, 44rem));
  padding: clamp(1.5rem, 2.2vw, 3.5rem);
  border: 1px solid rgb(148 163 184 / 55%);
  border-radius: 20px;
  background: rgb(255 255 255 / 42%);
  -webkit-backdrop-filter: blur(8px);
  backdrop-filter: blur(8px);
}

.login-header {
  margin-bottom: clamp(1.5rem, 2vw, 2.25rem);
}

.login-title {
  font-size: clamp(1.5rem, 1.4vw, 2.25rem);
  line-height: 1.2;
}

.login-description {
  font-size: var(--login-font-size);
  line-height: 1.5;
}

.login-form {
  display: grid;
  gap: clamp(1.25rem, 1.5vw, 1.75rem);
}

.login-panel :deep(.login-label) {
  font-size: var(--login-font-size);
  line-height: 1.5;
}

.login-panel :deep(.login-input) {
  min-height: clamp(3rem, 3.1vw, 3.75rem);
  padding-block: 0.75rem;
  padding-inline-start: 3rem;
  border-radius: 10px;
  font-size: var(--login-font-size);
  line-height: 1.5;
}

.login-panel :deep(.login-input-icon) {
  width: 1.25rem;
  height: 1.25rem;
}

.login-submit {
  min-height: clamp(3rem, 3.1vw, 3.75rem);
  border-radius: 10px;
  font-size: var(--login-font-size);
}

.login-footer {
  margin-top: clamp(1.5rem, 2vw, 2.25rem);
  font-size: clamp(0.75rem, 0.45vw, 0.9375rem);
  line-height: 1.5;
}

.login-logo {
  display: grid;
  place-items: center;
  width: clamp(5rem, 5vw, 6.5rem);
  height: auto;
  aspect-ratio: 1;
  margin: 0 auto 1rem;
  border: 1px solid rgb(148 163 184 / 45%);
  border-radius: 50%;
  background: rgb(255 255 255 / 50%);
}

.login-logo-image {
  width: 85%;
  height: auto;
}

/* Wide screens: stretch only the empty middle, preserving both branded sides.
   Source: 1711 x 919; left strip 780px, right strip 410px, full source height. */
@media (min-aspect-ratio: 2/1) and (min-width: 1600px) {
  .login-artwork {
    position: absolute;
    inset: 0;
    display: block;
    container-type: size;
    pointer-events: none;
  }

  .login-artwork::before {
    position: absolute;
    inset: 0;
    content: "";
    border-image-source: url("/images/Background_login.png");
    border-image-slice: 0 410 0 780 fill;
    border-image-width: 0 44.613cqh 0 84.875cqh;
    border-image-repeat: stretch;
  }
}

@media (max-width: 1023px) {
  .login-page {
    background-position: right center;
  }

  .login-page::before {
    position: absolute;
    inset: 0;
    content: "";
    background: linear-gradient(
      135deg,
      rgb(245 249 255 / 92%),
      rgb(235 245 255 / 76%)
    );
  }

  .login-layout {
    grid-template-columns: minmax(0, 1fr);
  }

  .login-panel {
    grid-column: 1;
    width: min(100%, 32rem);
  }
}

/* Short laptop/landscape windows may scroll, but never clip the form. */
@media (max-height: 740px) and (min-width: 1024px) {
  .login-panel {
    padding-block: 1.5rem;
  }

  .login-logo {
    width: 4rem;
  }

  .login-header {
    margin-bottom: 1.25rem;
  }

  .login-footer {
    margin-top: 1.25rem;
  }
}
</style>
