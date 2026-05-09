import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { BrowserRouter, Route, Routes } from "react-router-dom";
import { Toaster as Sonner } from "@/components/ui/sonner";
import { Toaster } from "@/components/ui/toaster";
import { TooltipProvider } from "@/components/ui/tooltip";
import Dashboard from "./pages/Dashboard";
import Insights from "./pages/Insights";
import SettingsPage from "./pages/SettingsPage";
import TodoPage from "./pages/Todo";
import Rhythm from "./pages/Rhythm";
import Coach from "./pages/Coach";
import NotFound from "./pages/NotFound";
import { CycleTheme } from "./components/CycleTheme";
import { InstallBanner } from "./components/InstallBanner";

const queryClient = new QueryClient();

const AppRoutes = () => (
  <Routes>
    <Route path="/" element={<Dashboard />} />
    <Route path="/todo" element={<TodoPage />} />
    <Route path="/rhythm" element={<Rhythm />} />
    <Route path="/coach" element={<Coach />} />
    <Route path="/insights" element={<Insights />} />
    <Route path="/settings" element={<SettingsPage />} />
    <Route path="*" element={<NotFound />} />
  </Routes>
);

const App = () => (
  <QueryClientProvider client={queryClient}>
    <TooltipProvider>
      <Toaster />
      <Sonner />
      <BrowserRouter>
        <CycleTheme />
        <AppRoutes />
        <InstallBanner />
      </BrowserRouter>
    </TooltipProvider>
  </QueryClientProvider>
);

export default App;
