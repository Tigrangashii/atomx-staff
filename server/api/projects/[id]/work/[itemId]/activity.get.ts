import { workContext } from "../../../../../utils/work";

/** Comments and history of one item; workContext already checked visibility. */
export default defineEventHandler(async (event) => {
  const { admin, itemId } = await workContext(event);
  const [comments, events, attachments] = await Promise.all([
    admin
      .from("work_item_comments")
      .select("id,author_name,body,created_at")
      .eq("work_item_id", itemId)
      .order("created_at")
      .limit(200),
    admin
      .from("business_events")
      .select("id,action,actor_name,reason,created_at")
      .eq("entity_type", "work_item")
      .eq("entity_id", itemId)
      .order("created_at", { ascending: false })
      .limit(100),
    admin
      .from("work_item_attachments")
      .select("id,file_name,size_bytes,uploaded_by,uploader_name,created_at")
      .eq("work_item_id", itemId)
      .order("created_at"),
  ]);
  if (comments.error || events.error || attachments.error)
    throw createError({ statusCode: 503, message: "Historia nuk u ngarkua." });
  return {
    comments: comments.data,
    events: events.data,
    attachments: attachments.data,
  };
});
