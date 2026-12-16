<template>
  <!-- UApp provides the toaster, tooltips and overlays used by Nuxt UI. -->
  <UApp :toaster="{ position: 'bottom-right', duration: 5000 }">
    <NuxtRouteAnnouncer />
    <NuxtLayout>
      <NuxtPage />
    </NuxtLayout>
  </UApp>
</template>
