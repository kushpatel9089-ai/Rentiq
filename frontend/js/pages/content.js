import { requireAuth } from '../services/api.js';
import { renderSidebar } from '../components/sidebar.js';
import { renderHeader } from '../components/header.js';

requireAuth();
renderSidebar('content');
renderHeader({
  breadcrumb: 'App content',
  title: 'Content',
});
