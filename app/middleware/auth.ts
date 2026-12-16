export default defineNuxtRouteMiddleware(async () => {
  const client = useSupabaseClient();
  // The user ref can lag behind a just-completed sign-in; read the session.
  const { data } = await client.auth.getSession();
  const userId = data.session?.user.id;
  if (!userId) return navigateTo("/login");

  // UX guard only: API routes and RLS remain the authorization boundary.
  // Checked once per signed-in user, not on every navigation.
  const activeUser = useState<string | null>("atomx-active-user", () => null);
  if (activeUser.value === userId) return;

  const { data: profile, error } = await client
    .from("profiles")
    .select("is_active")
    .eq("id", userId)
    .maybeSingle();
  // A transient read failure must not lock out an active employee.
  if (error) return;
  if (!profile?.is_active) {
    await client.auth.signOut();
    return navigateTo({ path: "/login", query: { inactive: "1" } });
  }
  activeUser.value = userId;
});
