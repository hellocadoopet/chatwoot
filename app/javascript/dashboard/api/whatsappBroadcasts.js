/* global axios */
import ApiClient from './ApiClient';

class WhatsappBroadcastsAPI extends ApiClient {
  constructor() {
    super('whatsapp_broadcasts', { accountScoped: true });
  }

  // Sent as multipart so an image or video can ride along.
  save(id, fields) {
    const form = new FormData();
    Object.entries(fields).forEach(([key, value]) => {
      if (value === undefined || value === null) return;
      if (Array.isArray(value)) {
        if (!value.length) form.append(`${key}[]`, '');
        value.forEach(item => form.append(`${key}[]`, item));
      } else form.append(key, value);
    });
    return id
      ? axios.patch(`${this.url}/${id}`, form)
      : axios.post(this.url, form);
  }

  preview(params) {
    return axios.get(`${this.url}/preview`, { params });
  }

  start(id) {
    return axios.post(`${this.url}/${id}/start`);
  }

  pause(id) {
    return axios.post(`${this.url}/${id}/pause`);
  }
}

export default new WhatsappBroadcastsAPI();
