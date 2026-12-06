// Reads AllSet's live CurseForge settings in the authors console, for `python scripts/curseforge_page.py`.
// Run the whole file as it is (Claude_Browser__javascript_tool) in the Claude app's built-in browser, signed in, on
// any page of https://authors.curseforge.com: the console's own read endpoints, with Holger's sign-in; nothing is
// written. Its value is one JSON string, {"payload": {...}, "sha256": "..."}: save it unchanged as live.json. The
// script checks the sha256, so a character lost or changed on the way is caught. Read only: the skill never writes
// through these endpoints, only through the console's forms.
(async () => {
  const P = "1846214";
  const range = (n) => "&range=%5B0%2C" + n + "%5D&sort=%5B%22id%22%2C%22DESC%22%5D";
  const get = async (path) => {
    const r = await fetch("/_api/" + path, { credentials: "include" });
    if (!r.ok) throw new Error(path + ": HTTP " + r.status + (r.status === 401 ? " (signed out: sign in again)" : ""));
    return r.json();
  };
  const project = await get("projects/" + P);
  const desc = await get("projects/description/" + P);
  const relations = await get("project-default-relations?filter=%7B%22projectId%22%3A%22" + P + "%22%7D" + range(49));
  const source = await get("project-source/source/" + P);
  const license = await get("project-license/license/" + P);
  const licenseTypes = (await get("project-license/license-types")).licenseTypes || [];
  const cats = (await get("projects/1/categories")).categories || [];
  const subs = (await get("projects/1/sub-categories")).categories || [];
  const social = await get("projects/social-links/" + P);
  const images = await get("image-attachments/" + P + "?filter=%7B%7D" + range(49));
  const files = await get("project-files?filter=%7B%22projectId%22%3A%22" + P + "%22%7D&range=%5B0%2C19%5D&sort=%5B%22DateCreated%22%2C%22DESC%22%5D");
  const catName = (list, id) => (list.find((c) => c.value === id) || { name: "id " + id }).name;
  const lic = licenseTypes.find((l) => l.id === license.licenseId);
  const releaseType = { 1: "release", 2: "beta", 3: "alpha" };
  const relationType = { 1: "embeddedLibrary", 2: "optionalDependency", 3: "requiredDependency", 4: "tool",
    5: "incompatible", 6: "include" };
  const payload = {
    readAt: new Date().toISOString(),
    name: project.name,
    slug: project.slug,
    summary: project.summary,
    logoUrl: project.avatarUrl,
    mainCategory: catName(cats, project.primaryCategoryId),
    additionalCategories: (project.subCategoryIds || []).map((id) => catName(subs, id)).sort(),
    allowComments: project.allowComments,
    unlisted: project.unlisted,
    projectPages: project.enableProjectPages,
    author: project.author,
    license: lic ? lic.label.trim() : "id " + license.licenseId,
    allowDistribution: license.allowDistribution,
    sourceUrl: source.sourceHostUrl || null,
    socialLinks: (social.links || []).map((l) => l.url || l.link || JSON.stringify(l)),
    descriptionType: desc.DescriptionType,
    descriptionHtml: desc.Description,
    // The console answers each relation as {projectSlug, projectName, type: 1-6} (seen 6 Dec 2026), the types in its
    // dropdown's order; a slug or type it can't find is null, and the diff then stops and asks for this script to be
    // updated from "raw"
    defaultRelations: (Array.isArray(relations) ? relations : relations.data || []).map((r) => ({
      slug: r.slug || r.projectSlug || r.relatedProjectSlug || (r.project && r.project.slug) || null,
      name: r.name || r.projectName || (r.project && r.project.name) || null,
      type: typeof (r.relationType || r.type) === "string" ? r.relationType || r.type
        : relationType[r.relationType || r.type] || null,
      raw: r,
    })),
    gallery: (Array.isArray(images) ? images : []).sort((a, b) => a.displayIndex - b.displayIndex).map((i) => ({
      id: i.id, title: i.title, description: i.description, url: i.url, featured: i.isFeatured,
    })),
    files: (Array.isArray(files) ? files : []).map((f) => ({
      id: f.id, fileName: f.fileName, displayName: f.displayName, releaseType: releaseType[f.releaseType] || f.releaseType,
      status: f.status, date: f.dateCreated, gameVersions: (f.gameVersions || []).map((v) => v.Label || v.label),
    })),
  };
  const body = JSON.stringify(payload);
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(body));
  const sha256 = [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
  return JSON.stringify({ payload, sha256 });
})()
