import { FormEvent, useEffect, useState } from "react";
import { apiRequest, Task } from "./api";

export function App() {
  const [token, setToken] = useState<string>(() => localStorage.getItem("taskops_token") ?? "");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [tasks, setTasks] = useState<Task[]>([]);
  const [title, setTitle] = useState("");
  const [priority, setPriority] = useState<"low" | "medium" | "high">("medium");
  const [editingId, setEditingId] = useState<number | null>(null);
  const [editTitle, setEditTitle] = useState("");
  const [editPriority, setEditPriority] = useState<"low" | "medium" | "high">("medium");
  const [health, setHealth] = useState("checking...");
  const [error, setError] = useState("");

  useEffect(() => {
    apiRequest<{ status: string }>("/health")
      .then((d) => setHealth(d.status))
      .catch(() => setHealth("unreachable"));
  }, []);

  useEffect(() => {
    if (!token) return;
    apiRequest<Task[]>("/tasks", {}, token)
      .then(setTasks)
      .catch((e: Error) => {
        setError(e.message);
        if (e.message.toLowerCase().includes("credential") || e.message.toLowerCase().includes("auth")) {
          localStorage.removeItem("taskops_token");
          setToken("");
        }
      });
  }, [token]);

  const handleAuth = async (mode: "login" | "register", e: FormEvent) => {
    e.preventDefault();
    setError("");
    if (!email.trim() || password.length < 8) {
      setError("Enter a valid email and a password of at least 8 characters.");
      return;
    }
    try {
      const res = await apiRequest<{ access_token: string }>(`/auth/${mode}`, {
        method: "POST",
        body: JSON.stringify({ email: email.trim(), password }),
      });
      localStorage.setItem("taskops_token", res.access_token);
      setToken(res.access_token);
    } catch (err) {
      setError((err as Error).message);
    }
  };

  const handleCreate = async (e: FormEvent) => {
    e.preventDefault();
    setError("");
    try {
      const created = await apiRequest<Task>(
        "/tasks",
        { method: "POST", body: JSON.stringify({ title, priority }) },
        token
      );
      setTasks((prev) => [created, ...prev]);
      setTitle("");
    } catch (err) {
      setError((err as Error).message);
    }
  };

  const handleToggle = async (t: Task) => {
    setError("");
    try {
      const updated = await apiRequest<Task>(
        `/tasks/${t.id}`,
        { method: "PATCH", body: JSON.stringify({ done: !t.done }) },
        token
      );
      setTasks((prev) => prev.map((x) => (x.id === updated.id ? updated : x)));
    } catch (err) {
      setError((err as Error).message);
    }
  };

  const startEdit = (t: Task) => {
    setEditingId(t.id);
    setEditTitle(t.title);
    setEditPriority(t.priority);
  };

  const handleSaveEdit = async (id: number) => {
    setError("");
    if (editTitle.trim().length < 2) {
      setError("Task title must be at least 2 characters.");
      return;
    }
    try {
      const updated = await apiRequest<Task>(
        `/tasks/${id}`,
        { method: "PATCH", body: JSON.stringify({ title: editTitle.trim(), priority: editPriority }) },
        token
      );
      setTasks((prev) => prev.map((x) => (x.id === updated.id ? updated : x)));
      setEditingId(null);
    } catch (err) {
      setError((err as Error).message);
    }
  };

  const handleDelete = async (id: number) => {
    setError("");
    try {
      await apiRequest<void>(`/tasks/${id}`, { method: "DELETE" }, token);
      setTasks((prev) => prev.filter((x) => x.id !== id));
    } catch (err) {
      setError((err as Error).message);
    }
  };

  return (
    <main className="container">
      <div className="card" style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
        <div>
          <h1 style={{ margin: 0, fontSize: "1.4rem" }}>TaskOps Console</h1>
          <small style={{ color: "#94a3b8" }}>Nginx + React/TS + FastAPI + PostgreSQL</small>
        </div>
        <span>API Health: <strong>{health}</strong></span>
      </div>

      {error && <div className="card" role="alert" style={{ borderColor: "#ef4444", color: "#fca5a5" }}>{error}</div>}

      {!token ? (
        <form className="card" onSubmit={(e) => handleAuth("login", e)}>
          <h2>Sign In or Register</h2>
          <div style={{ display: "grid", gap: "0.75rem" }}>
            <input type="email" required placeholder="engineer@example.com" value={email} onChange={(e) => setEmail(e.target.value)} />
            <input type="password" required minLength={8} placeholder="Password (min 8 chars)" value={password} onChange={(e) => setPassword(e.target.value)} />
            <div style={{ display: "flex", gap: "0.5rem" }}>
              <button type="submit">Login</button>
              <button type="button" className="secondary" onClick={(e) => handleAuth("register", e)}>Register</button>
            </div>
          </div>
        </form>
      ) : (
        <>
          <form className="card" onSubmit={handleCreate} style={{ display: "flex", gap: "0.5rem", flexWrap: "wrap" }}>
            <input style={{ flex: 1, minWidth: "200px" }} required minLength={2} placeholder="New engineering task..." value={title} onChange={(e) => setTitle(e.target.value)} />
            <select aria-label="New task priority" value={priority} onChange={(e) => setPriority(e.target.value as Task["priority"])}>
              <option value="low">low</option>
              <option value="medium">medium</option>
              <option value="high">high</option>
            </select>
            <button type="submit">Add Task</button>
            <button type="button" className="secondary" onClick={() => { localStorage.removeItem("taskops_token"); setToken(""); setTasks([]); setError(""); }}>Logout</button>
          </form>

          <div className="card">
            <h2 style={{ marginTop: 0 }}>Tasks ({tasks.length})</h2>
            {tasks.map((t) => (
              <div key={t.id} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: "0.5rem", padding: "0.55rem 0", borderBottom: "1px solid #1e293b", flexWrap: "wrap" }}>
                {editingId === t.id ? (
                  <div style={{ display: "flex", gap: "0.4rem", flex: 1, flexWrap: "wrap" }}>
                    <input aria-label="Edit task title" style={{ flex: 1, minWidth: "160px" }} value={editTitle} onChange={(e) => setEditTitle(e.target.value)} />
                    <select aria-label="Edit task priority" value={editPriority} onChange={(e) => setEditPriority(e.target.value as Task["priority"])}>
                      <option value="low">low</option>
                      <option value="medium">medium</option>
                      <option value="high">high</option>
                    </select>
                    <button type="button" onClick={() => handleSaveEdit(t.id)}>Save</button>
                    <button type="button" className="secondary" onClick={() => setEditingId(null)}>Cancel</button>
                  </div>
                ) : (
                  <>
                    <label style={{ display: "flex", gap: "0.5rem", alignItems: "center", cursor: "pointer", flex: 1 }}>
                      <input type="checkbox" checked={t.done} onChange={() => handleToggle(t)} />
                      <span style={{ textDecoration: t.done ? "line-through" : "none" }}>{t.title}</span>
                      <small style={{ color: "#38bdf8" }}>[{t.priority}]</small>
                    </label>
                    <div style={{ display: "flex", gap: "0.4rem" }}>
                      <button type="button" className="secondary" onClick={() => startEdit(t)}>Edit</button>
                      <button type="button" className="secondary" onClick={() => handleDelete(t.id)}>Delete</button>
                    </div>
                  </>
                )}
              </div>
            ))}
          </div>
        </>
      )}
    </main>
  );
}

export default App;
