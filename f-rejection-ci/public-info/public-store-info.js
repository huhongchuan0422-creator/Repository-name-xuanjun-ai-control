'use strict';

// Only customer.store may supply a reviewed disclosure. Never derive it from
// the private contact, onboarding documents, directory or current location.
function text(value, max) {
  return typeof value === 'string' && !/[\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]/.test(value) &&
    Array.from(value).length <= max ? value.trim() : '';
}

function publicInfo(raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const info = {};
  const phone = text(raw.phone, 24);
  const dial = phone.replace(/[ ()-]/g, '');
  if (/^\+?[\d ()-]+$/.test(phone) && /^\+?\d{7,15}$/.test(dial)) info.phone = phone;
  for (const [field, max] of [['address',120], ['business_hours',100], ['description',500]]) {
    const value = text(raw[field], max);
    if (value) info[field] = value;
  }
  // GCJ-02 only. An address alone remains readable, never a map target.
  const {latitude, longitude} = raw;
  if (info.address && Number.isFinite(latitude) && Number.isFinite(longitude) &&
      Math.abs(latitude) <= 90 && Math.abs(longitude) <= 180 && (latitude || longitude)) {
    info.latitude = latitude;
    info.longitude = longitude;
    info.canNavigate = true;
  }
  return Object.keys(info).length ? info : null;
}

function nativeStore(row, request) {
  return !!row && !!request && row.id === request.id && /^[a-f0-9]{64}$/.test(row.id) &&
    !row.is_demo && !row.platform_showcase && !row.platform_self_operated;
}

function summary(row) {
  if (!row || typeof row !== 'object' || Array.isArray(row)) return row;
  const out = {...row};
  for (const field of ['public_info','phone','address','latitude','longitude','business_hours',
                       'contact','contact_phone','contact_name','biz_store_address','business_info']) {
    delete out[field];
  }
  return out;
}

function onDetail(page, request) {
  return request && page._detailRequest === request && page.data.viewMode === 'store-detail' &&
    page.data.detailState === 'READY' && nativeStore(page.data.selectedRecommendation,request);
}

function current(page, request) {
  return onDetail(page,request) && !page._publicHidden && page.data.sessionReady &&
    page.customerReadCurrent(request) && (!request.session.isAuthenticated || request.session.isAuthenticated());
}

function clear(page, request) {
  if (!page._pageUnloaded && onDetail(page,request) && page.data.selectedRecommendation.public_info) {
    const row = {...page.data.selectedRecommendation};
    delete row.public_info;
    page.setData({selectedRecommendation:row});
  }
}

function toast(title) {
  if (typeof wx.showToast === 'function') wx.showToast({title,icon:'none'});
}

const methods = {
  directorySummaries(reply) {
    if (!reply || !Array.isArray(reply.records)) return reply;
    const list = {...reply,records:reply.records.map(summary)};
    if (reply.demo && typeof reply.demo === 'object' && !Array.isArray(reply.demo)) {
      list.demo = {...reply.demo,record:summary(reply.demo.record)};
    }
    return list;
  },
  reviewedStoreDetail(row,request) {
    if (!row || typeof row !== 'object' || Array.isArray(row)) return row;
    const out = summary(row);
    if (nativeStore(row,request) && !this._publicHidden) {
      const info = publicInfo(row.public_info);
      if (info) out.public_info = info;
    }
    return out;
  },
  hidePublicStoreInfo() {
    this._publicHidden = true;
    this._publicCheck = null;
    clear(this,this._detailRequest);
  },
  showPublicStoreInfo() {
    const hidden = this._publicHidden;
    this._publicHidden = false;
    const request = this._detailRequest;
    // Let the original onShow finish resolving scene and view first.
    if (hidden) return Promise.resolve().then(() => {
      if (current(this,request)) return this.checkPublicStoreInfo('refresh');
    });
  },
  callPublicStore() { return this.checkPublicStoreInfo('phone'); },
  navigatePublicStore() { return this.checkPublicStoreInfo('map'); },
  async checkPublicStoreInfo(action) {
    const request = this._detailRequest;
    if (!current(this,request)) { clear(this,request); return; }
    if (this._publicCheck && this._publicCheck.request === request) return;
    const before = this.data.selectedRecommendation.public_info;
    if (action === 'phone' && !(before && before.phone)) return;
    if (action === 'map' && !(before && before.canNavigate)) return;
    const check = {request};
    this._publicCheck = check;
    try {
      const row = await request.session.customer('store',this.publicStoreParams(request.id));
      if (this._publicCheck !== check) return;
      if (!current(this,request)) { clear(this,request); return; }
      if (!nativeStore(row,request) || !this.validPublicStore(row)) throw Error('INVALID_PUBLIC_RESPONSE');
      const next = this.reviewedStoreDetail(row,request).public_info;
      // Update only the optional fields. Keep the original photo presentation.
      const selectedRecommendation = {...this.data.selectedRecommendation};
      if (next) selectedRecommendation.public_info = next;
      else delete selectedRecommendation.public_info;
      this.setData({selectedRecommendation});
      if (action === 'refresh' || !current(this,request)) return;
      const fail = err => {
        if (current(this,request) && !/cancel/i.test(String(err && err.errMsg))) {
          toast(action === 'phone' ? '暂时无法拨号，请稍后重试' : '暂时无法打开地图，请稍后重试');
        }
      };
      if (action === 'phone' && next && before.phone === next.phone) {
        if (typeof wx.makePhoneCall !== 'function') return fail();
        wx.makePhoneCall({phoneNumber:next.phone.replace(/[ ()-]/g,''),fail});
      } else if (action === 'map' && next && next.canNavigate && before.address === next.address &&
                 before.latitude === next.latitude && before.longitude === next.longitude) {
        if (typeof wx.openLocation !== 'function') return fail();
        wx.openLocation({name:row.name,address:next.address,latitude:next.latitude,longitude:next.longitude,fail});
      } else toast('店铺资料已更新，请重新查看');
    } catch (error) {
      if (this._publicCheck !== check || this._detailRequest !== request) return;
      clear(this,request);
      if (this.customerReadDenied(request,error || {})) return;
      if (action !== 'refresh' && current(this,request)) toast('暂时无法核实店铺资料，请重试');
    } finally {
      if (this._publicCheck === check) this._publicCheck = null;
    }
  },
};

module.exports = {methods,publicInfo};
