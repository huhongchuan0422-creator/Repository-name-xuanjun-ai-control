'use strict';

const {findStores, MAX_KEYWORD} = require('./directory-search');

const methods = {
  setMerchantSearchInput(event) {
    this._merchantSearch = null;
    this._merchantSearchResultToken = null;
    this._merchantSearchContinuation = null;
    this.setData({merchantSearchInput: event.detail.value, merchantSearchState: '', merchantSearchRows: [], merchantSearchLimited: false, merchantSearchMore: false});
  },
  cancelMerchantSearch() {
    this._merchantSearch = null;
    this._merchantSearchResultToken = null;
    this._merchantSearchContinuation = null;
    this.setData({merchantSearchInput: '', merchantSearchState: '', merchantSearchRows: [], merchantSearchLimited: false, merchantSearchMore: false});
  },
  async submitMerchantSearch() {
    this._merchantSearch = null;
    this._merchantSearchResultToken = null;
    this._merchantSearchContinuation = null;
    const keyword = this.data.merchantSearchInput.trim();
    this.setData({merchantSearchRows: [], merchantSearchLimited: false, merchantSearchMore: false});
    if (!keyword || keyword.length > MAX_KEYWORD) {
      this.setData({merchantSearchState: 'INVALID'});
      return;
    }
    if (!this.session || !this.data.sessionReady) {
      this.setData({merchantSearchState: 'SIGNED_OUT'});
      return;
    }
    const token = this.customerReadToken();
    const category = this.data.categoryId;
    return this.runMerchantSearch({keyword, token, category});
  },
  continueMerchantSearch() {
    if (this._merchantSearch) return;
    const next = this._merchantSearchContinuation;
    if (!next || !this.customerReadCurrent(next.token) || this.data.categoryId !== next.category) {
      this.cancelMerchantSearch();
      return;
    }
    return this.runMerchantSearch(next);
  },
  async runMerchantSearch({keyword, token, category, continuation}) {
    const request = {token, category};
    this._merchantSearch = request;
    const isCurrent = () => this._merchantSearch === request &&
      this.data.categoryId === category && this.customerReadCurrent(token);
    this.setData({merchantSearchState: 'LOADING'});
    try {
      const result = await findStores({
        keyword, category, continuation, isCurrent, read: params => token.session.customer('directory', params),
        accepts: record => this.validPublicStore(record),
        inCategory: (record, selected) => this.directoryVisible(record, selected),
      });
      if (!result || !isCurrent()) return;
      this._merchantSearchResultToken = token;
      this._merchantSearchContinuation = result.continuation ?
        {keyword, token, category, continuation: result.continuation} : null;
      this.setData({merchantSearchState: 'READY', merchantSearchRows: result.records,
        merchantSearchLimited: result.limited, merchantSearchMore: Boolean(result.continuation)});
    } catch (error) {
      if (!isCurrent() || this.customerReadDenied(token, error)) return;
      this.setData({merchantSearchState: 'FAILED'});
    } finally {
      if (this._merchantSearch === request) {
        this._merchantSearch = null;
        // An invalidated session may not call the page's revocation hook immediately.
        if (!this.customerReadCurrent(token)) this.cancelMerchantSearch();
      }
    }
  },
  findMerchantSearchRow(id) {
    if (!this._merchantSearchResultToken || !this.customerReadCurrent(this._merchantSearchResultToken)) return null;
    return this.data.merchantSearchRows.find(row => row.id === id);
  },
  clearOutdatedMerchantSearch() {
    if (this._merchantSearchResultToken && !this.customerReadCurrent(this._merchantSearchResultToken)) {
      this.cancelMerchantSearch();
    }
  },
};

module.exports = {
  methods,
  data: {merchantSearchInput: '', merchantSearchState: '', merchantSearchRows: [], merchantSearchLimited: false, merchantSearchMore: false},
};
